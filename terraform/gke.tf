# Variant cluster = managed-k8s-if-credits -> GKE Standard, zonal (the management
# fee of one zonal cluster is covered by the free tier), 2 nodes paid from the
# $300 trial credit. Fallback if credits run out: k3s on 2 VMs (see ADR 0001).

resource "google_service_account" "nodes" {
  account_id   = "${var.prefix}-k8s"
  display_name = "${var.prefix} GKE nodes (minimal rights)"
}

resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

resource "google_container_cluster" "gke" {
  name     = "${var.prefix}-gke"
  location = var.zone

  network    = google_compute_network.vpc.id
  subnetwork = google_compute_subnetwork.private.id

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false # the project must be destroyable (5.12)

  release_channel { channel = "REGULAR" }
  datapath_provider = "ADVANCED_DATAPATH" # Dataplane V2: enforces NetworkPolicy

  ip_allocation_policy {
    cluster_secondary_range_name  = "${var.prefix}-pods"
    services_secondary_range_name = "${var.prefix}-services"
  }

  private_cluster_config {
    enable_private_nodes    = true  # nodes have no external IPs
    enable_private_endpoint = false # API reachable for kubectl/CD, limited below
    master_ipv4_cidr_block  = local.master_cidr
  }

  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.master_authorized_cidrs
      content {
        cidr_block   = cidr_blocks.value
        display_name = "admin-${cidr_blocks.key}"
      }
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Logs/metrics of the app go to Loki/Prometheus in the cluster (variant loki-alloy);
  # keep only system components in Cloud Logging/Monitoring to stay in the free tier.
  logging_config { enable_components = ["SYSTEM_COMPONENTS"] }
  monitoring_config { enable_components = ["SYSTEM_COMPONENTS"] }

  enable_shielded_nodes = true
  resource_labels       = { project = var.prefix }

  depends_on = [google_project_service.apis]
}

resource "google_container_node_pool" "main" {
  name       = "${var.prefix}-pool"
  cluster    = google_container_cluster.gke.id
  location   = var.zone
  node_count = var.node_count

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type    = var.node_machine_type
    disk_type       = "pd-standard"
    disk_size_gb    = 30
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    tags            = ["${var.prefix}-node"]
    labels          = { project = var.prefix }

    workload_metadata_config { mode = "GKE_METADATA" } # pods can't read node credentials
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
    metadata = { disable-legacy-endpoints = "true" }
  }
}
