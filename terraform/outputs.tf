output "cluster_name" {
  value = google_container_cluster.gke.name
}

output "get_credentials" {
  description = "Run this to point kubectl at the cluster"
  value       = "gcloud container clusters get-credentials ${google_container_cluster.gke.name} --zone ${var.zone} --project ${var.project_id}"
}

output "registry" {
  description = "Docker registry for the images"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "backup_bucket" {
  value = "gs://${google_storage_bucket.backups.name}"
}

output "uploads_bucket" {
  value = google_storage_bucket.uploads.name
}

output "secret_ids" {
  value = [for s in google_secret_manager_secret.secrets : s.secret_id]
}

output "github_wif_provider" {
  description = "GitHub repo variable GCP_WIF_PROVIDER"
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "github_deployer_sa" {
  description = "GitHub repo variable GCP_DEPLOYER_SA"
  value       = google_service_account.deployer.email
}

output "ops_vm_ssh" {
  description = "SSH through IAP (no open port 22 to the internet)"
  value       = "gcloud compute ssh ${google_compute_instance.ops.name} --zone ${var.zone} --tunnel-through-iap"
}

output "subnets" {
  value = {
    private  = google_compute_subnetwork.private.ip_cidr_range
    public   = google_compute_subnetwork.public.ip_cidr_range
    pods     = local.pods_cidr
    services = local.services_cidr
    master   = local.master_cidr
  }
}
