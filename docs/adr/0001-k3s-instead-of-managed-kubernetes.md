# 0001. k3s on two EC2 instead of managed Kubernetes

Status: accepted · 2026-12-18

## Context
My variant says `cluster: managed-k8s-if-credits`. I started on GCP (GKE), but the GCP free trial in Kazakhstan requires a prepayment, so I moved to AWS Academy Learner Lab. EKS costs $0.10/hour for the control plane alone, on top of the nodes, and Learner Lab credits are limited. Learner Lab also cannot create IAM roles, which EKS node groups and IRSA need.

## Decision
Use the allowed fallback: k3s on two EC2 instances (t3.medium). The server node is in the public subnet (Traefik ingress, Elastic IP); the agent node is in the private subnet and runs PostgreSQL. Both are created by Terraform and bootstrapped by cloud-init user data.

## Alternatives
* EKS — real managed control plane, but $73/month extra and needs IAM roles Learner Lab does not allow.
* GKE — blocked by the prepayment.
* kind/minikube on a laptop — not a real cluster (half the orchestration points).

## Consequences
+ Real two-node cluster in a real VPC, cheap, fully in Terraform.
− I operate the control plane myself (single server = single point of failure for the API; workloads on the agent keep running).
− Upgrades of k3s are manual (`k3s_version` variable).
