terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
  # State is NOT in git (see .gitignore). For remote state copy backend.tf.example
  # to backend.tf after creating the bucket with ops/bootstrap-aws.sh.
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project = var.prefix
      Managed = "terraform"
    }
  }
}
