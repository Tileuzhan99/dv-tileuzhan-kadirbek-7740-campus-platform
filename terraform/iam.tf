# Workload Identity: Kubernetes service accounts act as GCP service accounts.
# No JSON keys anywhere (VMs, pods, CI).

locals {
  ns        = var.prefix
  wi_member = "serviceAccount:${var.project_id}.svc.id.goog"
  # GCP service account ids are max 30 chars: full prefix (26) + a 3-letter role
  gsa_suffix = { app = "app", backup = "bkp", secrets = "eso" }
  prod_ksa   = { app = "${var.prefix}-app", backup = "${var.prefix}-backup", secrets = "${var.prefix}-secrets" }
}

resource "google_service_account" "workload" {
  for_each     = local.prod_ksa
  account_id   = "${var.prefix}-${local.gsa_suffix[each.key]}"
  display_name = "${var.prefix} ${each.key} (Workload Identity)"
}

resource "google_service_account_iam_member" "workload_identity" {
  for_each           = local.prod_ksa
  service_account_id = google_service_account.workload[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "${local.wi_member}[${local.ns}/${each.value}]"
}

# External Secrets in the monitoring namespace (Grafana admin + app_ro password)
resource "google_service_account_iam_member" "eso_monitoring" {
  service_account_id = google_service_account.workload["secrets"].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "${local.wi_member}[monitoring/${var.prefix}-secrets]"
}

# app: read/write attachments in the uploads bucket only
resource "google_storage_bucket_iam_member" "app_uploads" {
  bucket = google_storage_bucket.uploads.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.workload["app"].email}"
}

resource "google_storage_bucket_iam_member" "app_uploads_bucket_read" {
  bucket = google_storage_bucket.uploads.name
  role   = "roles/storage.legacyBucketReader" # bucket.exists() for /readyz
  member = "serviceAccount:${google_service_account.workload["app"].email}"
}

# backup: may only create objects in the backups bucket (can't delete or read old ones)
resource "google_storage_bucket_iam_member" "backup_writer" {
  bucket = google_storage_bucket.backups.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.workload["backup"].email}"
}

# External Secrets: read only this project's secrets
resource "google_secret_manager_secret_iam_member" "eso" {
  for_each  = google_secret_manager_secret.secrets
  secret_id = each.value.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.workload["secrets"].email}"
}

# --- GitHub Actions -> GCP without keys: Workload Identity Federation ---

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "${var.prefix}-gh"
  display_name              = "GitHub Actions"
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }
  # Only this repository can get tokens
  attribute_condition = "assertion.repository == '${var.github_repository}'"
  oidc { issuer_uri = "https://token.actions.githubusercontent.com" }
}

resource "google_service_account" "deployer" {
  account_id   = "${var.prefix}-cd"
  display_name = "${var.prefix} GitHub Actions deployer"
}

resource "google_service_account_iam_member" "deployer_wif" {
  service_account_id = google_service_account.deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

resource "google_artifact_registry_repository_iam_member" "deployer_push" {
  repository = google_artifact_registry_repository.images.name
  location   = var.region
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.deployer.email}"
}

resource "google_project_iam_member" "deployer_gke" {
  project = var.project_id
  role    = "roles/container.developer" # deploy to the cluster, not manage it
  member  = "serviceAccount:${google_service_account.deployer.email}"
}
