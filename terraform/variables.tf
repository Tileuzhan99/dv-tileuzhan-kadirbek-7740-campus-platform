variable "project_id" {
  description = "GCP project id (e.g. dv-tileuzhan-kadirbek-7740-final)"
  type        = string
}

variable "prefix" {
  description = "Variant resource prefix: the start of every resource name"
  type        = string
  default     = "dv-tileuzhan-kadirbek-7740"
  validation {
    condition     = length(var.prefix) <= 26
    error_message = "Service account ids are prefix + 4 chars and must fit in 30."
  }
}

variable "region" {
  description = "Region; us-central1 has the Always Free e2-micro and 5 GB of Cloud Storage"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone of the zonal GKE cluster (one zonal cluster's management fee is free)"
  type        = string
  default     = "us-central1-a"
}

variable "vpc_cidr" {
  description = "Variant VPC CIDR; every subnet and secondary range is carved out of it"
  type        = string
  default     = "10.185.0.0/16"
}

variable "github_repository" {
  description = "owner/name of the GitHub repo allowed to deploy through Workload Identity Federation"
  type        = string
  default     = "Tileuzhan99/dv-tileuzhan-kadirbek-7740-campus-platform"
}

variable "node_machine_type" {
  description = "GKE node type; e2-medium (2 vCPU burst, 4 GB) fits app + PostgreSQL + monitoring on 2 nodes"
  type        = string
  default     = "e2-medium"
}

variable "node_count" {
  description = "GKE nodes (variant managed-k8s-if-credits: at least 2)"
  type        = number
  default     = 2
  validation {
    condition     = var.node_count >= 2
    error_message = "The variant needs a cluster with at least 2 nodes."
  }
}

variable "master_authorized_cidrs" {
  description = "CIDRs allowed to reach the Kubernetes API (your IP /32). GitHub-hosted runners have changing IPs, see ADR 0003."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
