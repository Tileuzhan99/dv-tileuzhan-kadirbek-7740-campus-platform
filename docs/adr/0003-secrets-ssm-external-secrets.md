# 0003. Secrets in SSM Parameter Store, delivered by External Secrets

Status: accepted · 2026-12-18

## Context
The app, PostgreSQL roles and Grafana need passwords. They must not be in git, in the Terraform state, in CI logs or in container images, and rotation must reach the pods.

## Decision
Terraform creates SecureString parameters `/dv-tileuzhan-kadirbek-7740/*` with a placeholder value and ignores later changes. `ops/set-secrets.sh` generates the real values (24 characters, policy min 15) and writes them straight to SSM. External Secrets Operator reads them with the node instance role (IMDSv2, hop limit 2) every minute and creates Kubernetes Secrets; pods read them as files (`*_FILE`).

## Alternatives
* AWS Secrets Manager — built-in rotation, but $0.40 per secret per month; standard SSM parameters are free.
* Sealed Secrets / SOPS in git — encrypted values in the repository, rotation needs a commit.
* Kubernetes Secrets created by hand — no audit trail, easy to lose.

## Consequences
+ No secret value ever touches git or the Terraform state; no AWS keys (instance role).
+ Rotation: `ops/set-secrets.sh rotate NAME` → synced within 1 minute.
− Every pod on a node can use the node role through IMDS (Learner Lab cannot create per-pod IAM roles); NetworkPolicies and namespaces limit the blast radius.
