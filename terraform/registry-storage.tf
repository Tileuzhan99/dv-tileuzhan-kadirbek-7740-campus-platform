resource "aws_ecr_repository" "app" {
  name                 = "${var.prefix}/volunteer-shifts"
  image_tag_mutability = "IMMUTABLE" # a tag (git SHA / semver) always means the same image
  force_delete         = true
  image_scanning_configuration { scan_on_push = true }
  encryption_configuration { encryption_type = "AES256" }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep the 20 newest images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 20 }
      action       = { type = "expire" }
    }]
  })
}

# --- buckets: private, encrypted ---
# Learner Lab's service control policy denies s3:GetBucketObjectLockConfiguration,
# which the aws_s3_bucket resource always reads, so the bucket itself is created
# and deleted with the aws cli (ADR 0005). Everything else about the buckets
# (public access block, encryption, lifecycle) is normal Terraform below.
resource "terraform_data" "bucket" {
  for_each = toset(["backups", "uploads"])
  input    = "${var.prefix}-${each.key}"

  provisioner "local-exec" {
    command = "aws s3api head-bucket --bucket ${self.input} || aws s3api create-bucket --bucket ${self.input} --region us-east-1"
  }
  provisioner "local-exec" {
    when    = destroy
    command = "aws s3 rb s3://${self.input} --force"
  }
}

locals {
  bucket = { for k, v in terraform_data.bucket : k => v.output }
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = local.bucket["backups"]
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "uploads" {
  bucket                  = local.bucket["uploads"]
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "all" {
  for_each = { backups = local.bucket["backups"], uploads = local.bucket["uploads"] }
  bucket   = each.value
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = local.bucket["backups"]
  rule {
    id     = "expire-backups-after-7-days"
    status = "Enabled"
    filter { prefix = "postgres/" }
    expiration { days = 7 }
    abort_incomplete_multipart_upload { days_after_initiation = 1 }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "uploads" {
  bucket = local.bucket["uploads"]
  rule {
    id     = "incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload { days_after_initiation = 1 }
  }
}
