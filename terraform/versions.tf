terraform {
  required_version = ">= 1.6"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
  # State is NOT in git. Remote state in a bucket: copy backend.tf.example to
  # backend.tf after creating the bucket with ops/bootstrap-gcp.sh.
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
  default_labels = {
    project = var.prefix
    managed = "terraform"
  }
}
