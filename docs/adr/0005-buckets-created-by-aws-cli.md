# 0005. S3 buckets are created with the aws cli from Terraform

Status: accepted · 2026-12-18

## Context
`terraform apply` failed in Learner Lab: after creating a bucket, the `aws_s3_bucket` resource reads its object lock configuration, and the Learner Lab service control policy explicitly denies `s3:GetBucketObjectLockConfiguration` (AccessDenied).

## Decision
A `terraform_data` resource creates each bucket with `aws s3api create-bucket` (only if `head-bucket` fails) and deletes it with `aws s3 rb --force` on `terraform destroy`. Public access block, encryption and lifecycle stay normal Terraform resources. Versioning is off, so `rb --force` can empty the bucket.

## Alternatives
* Create the buckets by hand and use a data source — not part of `apply`/`destroy`.
* Another AWS account — not available to students.

## Consequences
+ `apply` and `destroy` still create and remove everything.
− The machine running Terraform needs the aws cli; bucket drift (e.g. someone changes the name) is not detected.
− No object versioning (backups are already kept 7 days by the lifecycle rule).
