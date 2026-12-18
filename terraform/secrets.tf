# Placeholders only. Terraform creates the SecureString parameters with a dummy
# value and never manages the value afterwards (ignore_changes). Real values are
# generated and written by ops/set-secrets.sh, so they never appear in git,
# in the Terraform state or in CI logs.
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

resource "aws_ssm_parameter" "secrets" {
  for_each    = toset(local.secret_names)
  name        = "/${var.prefix}/${each.value}"
  description = "${var.prefix} ${each.value} (value set by ops/set-secrets.sh)"
  type        = "SecureString"
  value       = "PLACEHOLDER-set-by-ops-set-secrets"
  lifecycle {
    ignore_changes = [value]
  }
}
