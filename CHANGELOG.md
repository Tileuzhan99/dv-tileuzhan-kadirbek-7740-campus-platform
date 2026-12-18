# Changelog

All notable changes to this project. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [1.0.0] - 2026-12-18
### Added
- CD: build + Trivy on GitHub, push to ECR and deploy from a self-hosted runner on the k3s server; `main` → `dev`, tags → `production` with approval; rollback by redeploying any image tag (#17)
- README with architecture, variant table, runbook and cost; ADRs 0001–0004
- `ops/rotate-db-password.sh`: SSM → External Secrets → `ALTER ROLE` → rolling restart (#23)
### Changed
- Kubernetes add-ons pinned to existing chart versions; Traefik from k3s
### Fixed (found while deploying and in the drills)
- S3 buckets created with the aws cli: Learner Lab denies `GetBucketObjectLockConfiguration` (#20, ADR 0005)
- NAT instance rule never applied (systemd `ExecStart` is not a shell), so the private node could not join (#21)
- CD runner: no login shell → explicit `KUBECONFIG` and skopeo auth file (#22)
- health check no longer fails on pods that are terminating during a rollout (#24)
- drain drill dropped 34/180 requests with one Traefik replica → 2 replicas on different nodes + PDB, 180/180 after the fix (#25)

## [0.2.0] - 2026-12-18
### Added
- Kubernetes manifests: app (2 replicas, probes, PDB), HPA 60 %, PostgreSQL StatefulSet, migration Job, backup CronJob `44 2 * * *`, NetworkPolicies, External Secrets (#11)
- Monitoring and logging: alert rules (5xx > 1 %, p95 > 400 ms, restarts, DB down, backup missing), Grafana dashboard, Loki + Alloy with request_id (#13)
- Terraform for AWS Learner Lab: VPC 10.185.0.0/16, public/private subnets, k3s on 2 EC2, ECR, S3 (7-day backup lifecycle), SSM parameters (#15)
### Changed
- **BREAKING:** cloud moved from GCP to AWS (GCP trial needs a prepayment in Kazakhstan) (#15)

## [0.1.0] - 2026-12-17
### Added
- Volunteer shifts theme: location, start time, volunteers needed (#2)
- Password policy from the variant: min 15 characters, no symbol required (#2)
- CI security gates: gitleaks, Trivy image + config, pip-audit, password policy (#4)
- PostgreSQL roles admin / app_rw / app_ro, `passwordcheck` min 15, backup / restore / health-check scripts (#6)
- Terraform for GCP (later replaced) (#10)

[1.0.0]: https://github.com/Tileuzhan99/dv-tileuzhan-kadirbek-7740-campus-platform/compare/v0.2.0...v1.0.0
[0.2.0]: https://github.com/Tileuzhan99/dv-tileuzhan-kadirbek-7740-campus-platform/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Tileuzhan99/dv-tileuzhan-kadirbek-7740-campus-platform/releases/tag/v0.1.0
