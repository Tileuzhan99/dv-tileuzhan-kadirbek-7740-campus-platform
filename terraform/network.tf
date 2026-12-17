locals {
  # All ranges are inside the variant CIDR 10.185.0.0/16
  private_subnet_cidr = cidrsubnet(var.vpc_cidr, 4, 0)     # 10.185.0.0/20   GKE nodes
  public_subnet_cidr  = cidrsubnet(var.vpc_cidr, 8, 16)    # 10.185.16.0/24  ops VM
  services_cidr       = cidrsubnet(var.vpc_cidr, 4, 2)     # 10.185.32.0/20  k8s Services
  pods_cidr           = cidrsubnet(var.vpc_cidr, 2, 1)     # 10.185.64.0/18  k8s Pods
  master_cidr         = cidrsubnet(var.vpc_cidr, 12, 3200) # 10.185.200.0/28 GKE control plane
  iap_cidr            = "35.235.240.0/20"                  # Google IAP TCP forwarding
}

resource "google_compute_network" "vpc" {
  name                    = "${var.prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
  depends_on              = [google_project_service.apis]
}

# Private: GKE nodes have no external IPs; egress only through Cloud NAT.
resource "google_compute_subnetwork" "private" {
  name                     = "${var.prefix}-private"
  network                  = google_compute_network.vpc.id
  region                   = var.region
  ip_cidr_range            = local.private_subnet_cidr
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "${var.prefix}-pods"
    ip_cidr_range = local.pods_cidr
  }
  secondary_ip_range {
    range_name    = "${var.prefix}-services"
    ip_cidr_range = local.services_cidr
  }

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.1
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Public: the ops VM has an external IP but only IAP may SSH to it.
resource "google_compute_subnetwork" "public" {
  name                     = "${var.prefix}-public"
  network                  = google_compute_network.vpc.id
  region                   = var.region
  ip_cidr_range            = local.public_subnet_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.1
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "router" {
  name    = "${var.prefix}-router"
  network = google_compute_network.vpc.id
  region  = var.region
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.prefix}-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"
  subnetwork {
    name                    = google_compute_subnetwork.private.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# --- Firewall: GCP denies all ingress by default; we only open what is needed ---

resource "google_compute_firewall" "internal" {
  name          = "${var.prefix}-allow-internal"
  network       = google_compute_network.vpc.id
  direction     = "INGRESS"
  source_ranges = [var.vpc_cidr]
  allow { protocol = "tcp" }
  allow { protocol = "udp" }
  allow { protocol = "icmp" }
}

resource "google_compute_firewall" "iap_ssh" {
  name          = "${var.prefix}-allow-iap-ssh"
  network       = google_compute_network.vpc.id
  direction     = "INGRESS"
  source_ranges = [local.iap_cidr]
  target_tags   = ["${var.prefix}-ops"]
  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# The Traefik LoadBalancer Service (80/443) gets its own firewall rule from GKE.
# Nothing else is open from 0.0.0.0/0: PostgreSQL is a ClusterIP Service on
# nodes without external IPs, so it can't be reached from the internet.
