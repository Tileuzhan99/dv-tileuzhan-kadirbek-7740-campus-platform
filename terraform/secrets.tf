# Placeholders only: Terraform creates the secrets, never their values.
# Values are set with ops/set-secrets.sh (gcloud), so they are not in the state.
locals {
  secret_names = [
    "secret-key",
    "db-postgres-password",
    "db-admin-password",
    "db-app-rw-password",
    "db-app-ro-password",
    "grafana-admin-password",
  ]
}

resource "google_secret_manager_secret" "secrets" {
  for_each  = toset(local.secret_names)
  secret_id = "${var.prefix}-${each.value}"
  replication {
    auto {}
  }
  labels     = { project = var.prefix }
  depends_on = [google_project_service.apis]
}
