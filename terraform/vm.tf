# Small ops VM in the public subnet (Always Free e2-micro in us-central1).
# Bootstrapped by a startup script: installs tools and a systemd timer that runs
# ops/healthcheck.sh every 5 minutes (results in journald). SSH only via IAP.

resource "google_service_account" "ops" {
  account_id   = "${var.prefix}-ops"
  display_name = "${var.prefix} ops VM"
}

resource "google_project_iam_member" "ops_logs" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.ops.email}"
}

resource "google_compute_instance" "ops" {
  name         = "${var.prefix}-ops"
  machine_type = "e2-micro"
  zone         = var.zone
  tags         = ["${var.prefix}-ops"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.public.id
    access_config {} # ephemeral public IP for egress; ingress only SSH from IAP (firewall)
  }

  service_account {
    email  = google_service_account.ops.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE"
    block-project-ssh-keys = "TRUE"
    app-url                = "" # set after the ingress IP exists: gcloud compute instances add-metadata
    startup-script = templatefile("${path.module}/templates/ops-startup.sh.tftpl", {
      healthcheck = file("${path.module}/../ops/healthcheck.sh")
    })
  }

  allow_stopping_for_update = true
  depends_on                = [google_project_service.apis]
}
