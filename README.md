# Volunteer shifts — CSS4003 DevOps 2 final project

> Volunteer shifts: a small service where organisers publish volunteer shifts (title, location, start time, volunteers needed) and attach files. Built on the course `campus-app` template; the grade is about the platform around it.

Student: Tileuzhan Kadirbek · Track: **AWS (AWS Academy Learner Lab, us-east-1)** · Prefix: `dv-tileuzhan-kadirbek-7740`

## Architecture

```mermaid
flowchart TB
  user([Users]) -->|80 / 443| traefik
  subgraph vpc["VPC 10.185.0.0/16"]
    subgraph pub["public subnet 10.185.1.0/24"]
      server["k3s server (EC2 + Elastic IP)<br/>Traefik ingress · app pods<br/>Prometheus · Grafana · Loki · Alloy<br/>GitHub runner · NAT for the private subnet"]
      traefik[[Traefik]]
    end
    subgraph priv["private subnet 10.185.2.0/24 (no public IPs)"]
      agent["k3s agent (EC2)<br/>app pods · PostgreSQL 18 StatefulSet + PVC"]
    end
  end
  traefik --- server
  server <-->|cluster traffic, VPC only| agent
  server -.->|instance role, IMDSv2| aws[(ECR · S3 · SSM Parameter Store)]
  agent -.->|S3 gateway endpoint / NAT| aws
  gh[GitHub Actions] -->|CI on every PR| gh
  gh -->|CD job| server
```

* Public: only Traefik on 80/443. SSH (22) and the Kubernetes API (6443) are open to the admin IP only.
* Private: PostgreSQL runs on the agent node, has no public IP and is a ClusterIP service behind a NetworkPolicy.
* No AWS keys anywhere: nodes, pods (External Secrets, backups) and the CD runner use the Learner Lab instance role (`LabInstanceProfile`) through IMDSv2.

## My variant

| Field | Value | Where |
|---|---|---|
| theme | Volunteer shifts | `app/`, `APP_NAME` |
| resource_prefix | dv-tileuzhan-kadirbek-7740 | every Terraform / Kubernetes name |
| vpc_cidr | 10.185.0.0/16 | `terraform/network.tf` |
| db_engine | postgresql (self-hosted) | `k8s/base/postgres.yaml` |
| clickhouse_required | no | — |
| cluster | managed-k8s-if-credits → k3s on 2 EC2 | `terraform/compute.tf`, [ADR 0001](docs/adr/0001-k3s-instead-of-managed-kubernetes.md) |
| logging_stack | loki-alloy | `deploy/logging/` |
| password_min_length / symbol | 15 / no | `passwordcheck` in PostgreSQL, `PASSWORD_MIN_LENGTH`, CI job `password-policy` |
| hpa_cpu_target | 60 % | `k8s/base/hpa.yaml` |
| alerts | 5xx > 1 %, p95 > 400 ms | `deploy/monitoring/alert-rules.yaml` |
| backup | `44 2 * * *` UTC, 7 days | `k8s/base/backup-cronjob.yaml`, S3 lifecycle in `terraform/registry-storage.tf` |

## Runbook

```bash
# 0. Learner Lab: Start Lab, put the AWS CLI block into ~/.aws/credentials
# 1. infrastructure (~5 min) + k3s bootstraps itself from user data (~4 min)
cd terraform && echo 'admin_cidr = "<your ip>/32"' > terraform.tfvars
terraform init && terraform apply
# 2. on the server (ssh -i labsuser.pem ubuntu@<public_ip>), inside a clone of this repo
ops/set-secrets.sh init          # generate secrets straight into SSM
ops/install-platform.sh          # External Secrets, Prometheus/Grafana, Loki, Alloy
ops/install-runner.sh <token>    # GitHub self-hosted runner (Settings → Actions → Runners)
# 3. deploy: push to main (or re-run the cd workflow) → http://<public_ip>/
```

| Task | Command |
|---|---|
| health check | `ops/healthcheck.sh http://<public_ip>` (also a systemd timer every 5 min on the server) |
| backup now | `kubectl -n dv-tileuzhan-kadirbek-7740 create job --from=cronjob/dv-tileuzhan-kadirbek-7740-backup manual-1` |
| restore | `ops/restore.sh latest` |
| rotate a secret | `ops/set-secrets.sh rotate db-app-rw-password` → External Secrets syncs it within 1 min |
| roll back | Actions → cd → Run workflow → `image_tag=<previous tag>` (or `kubectl rollout undo deploy/dv-tileuzhan-kadirbek-7740-app`) |
| tear down | `terraform destroy` |

## CI/CD and security gates

* `ci.yml` on every PR (all required by branch protection): ruff + pytest + shellcheck, **gitleaks** (full history), **pip-audit**, **Trivy config** (Terraform + Kubernetes), **Trivy image** (HIGH/CRITICAL), **password policy** (min 15) and **db-roles** (real PostgreSQL 18: least privilege and `passwordcheck`).
* `cd.yml`: push to `main` → image tag = git SHA → `dev`; tag `vX.Y.Z` → `production` (needs approval); manual run with `image_tag` = rollback. Images in ECR are immutable.
* Accepted findings with reasons: [`.trivyignore`](.trivyignore), [`.gitleaks.toml`](.gitleaks.toml).

## Decisions

* [0001 k3s on two EC2 instead of managed Kubernetes](docs/adr/0001-k3s-instead-of-managed-kubernetes.md)
* [0002 the k3s server is the NAT for the private subnet](docs/adr/0002-nat-instance.md)
* [0003 secrets in SSM Parameter Store, delivered by External Secrets](docs/adr/0003-secrets-ssm-external-secrets.md)
* [0004 nightly pg_dump to S3 with a 7-day lifecycle](docs/adr/0004-backups-pg-dump-s3.md)
* [0005 S3 buckets are created with the aws cli (Learner Lab policy)](docs/adr/0005-buckets-created-by-aws-cli.md)

## Cost (us-east-1, on-demand)

| Item | $/hour | $/month if 24/7 |
|---|---|---|
| 2 × t3.medium | 0.0832 | 60.7 |
| public IPv4 (Elastic IP) | 0.005 | 3.7 |
| 2 × 30 GB gp3 | — | 4.8 |
| S3, ECR, SSM standard parameters | ~0 | < 1 |
| **Total** | **~0.09** | **~70** |

Learner Lab stops the instances when the session ends, so the real cost is the hours the lab is running (about $0.35 for a 4-hour session). Everything is removed with `terraform destroy` (buckets and the ECR repository have `force_destroy`).

<!-- template README below -->

## Template: campus-app

> **CSS4003 DevOps 2 — Final Project template (Narxoz University).** Click **“Use this template”** to create your own public repo.
> Assignment: [final-project.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project.pdf) · Rubric: [final-project-rubric.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project-rubric.pdf) · Report template: [final-project-report-template.pdf](https://weeebdev-edu.github.io/css4003/pdfs/final-project-report-template.pdf) · Free tier guide: [free-tier-guide.pdf](https://weeebdev-edu.github.io/css4003/pdfs/free-tier-guide.pdf)


A small, production-shaped web service that you **deploy and operate** for your
final project. The app is done for you, already observable and configurable.
Your job is everything around it: infrastructure, containers, orchestration,
CI/CD, secrets, monitoring, logging, security and the database.

Click **Use this template** to create your own repository (public, so it works
as a portfolio). Read your course's final-project assignment for the exact
requirements and your personal variant.

## What the app does

- Stores **items** (title, description) in a relational database:
  **PostgreSQL** or **MySQL**.
- Stores **attachments** in object storage: a local folder, **Amazon S3** or
  **Google Cloud Storage**.
- Optionally records every write as an event in **ClickHouse** (analytics).
- Exposes **health checks**, **Prometheus metrics** and **JSON logs**.
- Has a **password policy checker** you can use in your security checks.

## Run it locally (5 minutes)

You need Docker with Compose.

```bash
cp .env.example .env            # edit the values; never commit .env
docker compose up --build       # app + PostgreSQL
curl localhost:8000/readyz      # {"ready":true,...}
curl -X POST localhost:8000/api/items -H 'content-type: application/json' -d '{"title":"hello"}'
```

Other local setups:

```bash
# MySQL instead of PostgreSQL: switch DB_URL in .env to the mysql line, then
docker compose --profile mysql up --build
# ClickHouse analytics: uncomment CLICKHOUSE_URL in .env, then
docker compose --profile clickhouse up --build
# Prometheus (:9090) + Grafana (:3000, admin / GRAFANA_ADMIN_PASSWORD) with a ready dashboard
docker compose --profile monitoring up --build
# Port already taken on your machine? APP_PORT=8080 GRAFANA_PORT=3300 docker compose ...
```

Run the tests and the linter without Docker:

```bash
make venv && make test && make lint
```

## Configuration (environment variables)

Every setting is an environment variable. **Any secret can instead be read from
a file**: set `NAME_FILE=/path/to/file` (this is how Kubernetes and Docker
secrets are mounted).

| Variable | Required | Example / default | Meaning |
|---|---|---|---|
| `SECRET_KEY` | **yes** | 48 random chars | App secret. The app refuses to start if it's missing or shorter than 32 characters. |
| `DB_URL` | **yes** | `postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus` | Database. Use `mysql+pymysql://...` for MySQL. |
| `DB_PASSWORD` | if `DB_URL` has `${DB_PASSWORD}` | from your secret manager | Filled into `DB_URL` and URL-encoded by the app. |
| `CLICKHOUSE_URL` | no | `clickhouse://analytics:PW@clickhouse:8123/campus` | Enables the ClickHouse events table. |
| `STORAGE_BACKEND` | no | `local` · `s3` · `gcs` | Where attachments go. |
| `BUCKET` | for s3/gcs | `ivanov-230103-files` | Bucket name (or a folder for `local`). |
| `APP_NAME` | no | `campus-app` | Shown on the home page. |
| `APP_OWNER` | no | `Ivanov Ivan (230103001)` | **Put your name and ID here.** Shown on `/` and `/info`. |
| `APP_VERSION`, `GIT_SHA` | no | set by your CI | Shown on `/info`; useful to prove which release is running. |
| `LOG_LEVEL`, `LOG_FORMAT` | no | `INFO`, `json` | Logging. Keep JSON in production. |
| `PASSWORD_MIN_LENGTH` | no | `12` | Used by the password checker. |

Cloud credentials are **not** configured here. boto3 (AWS) and
google-cloud-storage (GCP) use their default credential chains: an instance
role or service account in the cloud, `AWS_ENDPOINT_URL` for local emulators.
Never put access keys in the image, the repo or `.env` files you commit.

## Endpoints

| Method & path | What it does |
|---|---|
| `GET /` | HTML page with app name, owner, version and the host that served it |
| `GET /info` | JSON: version, git sha, hostname, db engine, storage backend |
| `GET /healthz` | Liveness: the process is up (no dependencies checked) |
| `GET /readyz` | Readiness: database and storage reachable, else **503** |
| `GET /metrics` | Prometheus: `http_requests_total`, `http_request_duration_seconds`, `items_total`, `db_up` |
| `GET/POST /api/items` | List (with `limit`, `offset`) / create items |
| `GET/PUT/DELETE /api/items/{id}` | Read / update / delete one item |
| `POST/GET /api/items/{id}/attachment` | Upload / download a file (multipart field `file`, max 10 MB) |
| `POST /api/admin/check-password` | `{"password": "..."}` → which policy rules pass |

Interactive API docs: `http://localhost:8000/docs`.

## What's in the repo

```
app/                 the service (FastAPI, SQLAlchemy, prometheus-client)
app/sql/             EXAMPLE least-privilege roles for PostgreSQL / MySQL, ClickHouse DDL
tests/               pytest suite (uses SQLite, no services needed)
Dockerfile           multi-stage, non-root, with HEALTHCHECK
compose.yaml         LOCAL development only
deploy/local/        Prometheus + Grafana config for the local monitoring profile
.github/workflows/   ci.yml: lint + tests only
```

## What is deliberately left for you

The template stops at "runs on my laptop". Your project adds, depending on your
course and variant:

- **Infrastructure as code** (Terraform) for your cloud: AWS **or** GCP.
- **Networking**: your own VPC, subnets and firewall rules; the database is
  never reachable from the internet.
- **Orchestration**: Kubernetes manifests or a Helm chart (Deployment,
  Service, Ingress, probes using `/healthz` and `/readyz`, resource limits,
  autoscaling), or the platform your variant requires.
- **Database**: your own PostgreSQL / MySQL (and ClickHouse if your variant
  has it) with separate roles (`admin`, `app_rw`, `app_ro`), a password policy
  and backups. Start from `app/sql/`, then harden it.
- **Secrets**: a cloud secret manager (AWS Secrets Manager / SSM Parameter
  Store, or GCP Secret Manager), delivered to the app as env vars or files.
- **CI/CD**: extend `ci.yml` with image build, security checks (secret scan,
  image scan, dependency audit, password policy), push to a registry, deploy
  and rollback.
- **Monitoring and logging**: scrape `/metrics`, dashboards, alert rules,
  central collection of the JSON logs.

Keep the app code mostly as it is: you're graded on how you build, ship, secure
and run it, not on new features.
