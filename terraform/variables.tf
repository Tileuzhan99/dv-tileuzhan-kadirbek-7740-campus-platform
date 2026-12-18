variable "prefix" {
  description = "Variant resource prefix: the start of every resource name"
  type        = string
  default     = "dv-tileuzhan-kadirbek-7740"
}

variable "region" {
  description = "AWS Academy Learner Lab region"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Variant VPC CIDR; both subnets are carved out of it"
  type        = string
  default     = "10.185.0.0/16"
}

variable "admin_cidr" {
  description = "Your public IP as x.x.x.x/32 (curl ifconfig.me): the only source for SSH (22) and the Kubernetes API (6443)"
  type        = string
  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "admin_cidr must be a real CIDR such as 203.0.113.7/32, never 0.0.0.0/0."
  }
}

variable "instance_type" {
  description = "EC2 type of both k3s nodes (t3.medium: 2 vCPU, 4 GB)"
  type        = string
  default     = "t3.medium"
}

variable "k3s_version" {
  description = "Pinned k3s release"
  type        = string
  default     = "v1.33.6+k3s1"
}

variable "instance_profile" {
  description = "Learner Lab can't create IAM roles: use the provided LabInstanceProfile (LabRole)"
  type        = string
  default     = "LabInstanceProfile"
}

variable "key_name" {
  description = "EC2 key pair for emergency SSH (Learner Lab provides vockey)"
  type        = string
  default     = "vockey"
}
