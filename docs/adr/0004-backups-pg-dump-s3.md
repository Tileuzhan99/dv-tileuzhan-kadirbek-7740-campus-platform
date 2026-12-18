# 0004. Nightly pg_dump to S3 with a 7-day lifecycle

Status: accepted · 2026-12-18

## Context
PostgreSQL is self-hosted on a local-path volume of one node. If the node or the volume is lost, the data is lost. My variant: backups at `44 2 * * *` UTC, kept 7 days.

## Decision
A CronJob at `44 2 * * *` UTC runs `pg_dump` as the admin role (init container), then uploads the gzip file to `s3://dv-tileuzhan-kadirbek-7740-backups/postgres/` with the aws-cli image and the node instance role. An S3 lifecycle rule deletes backups after 7 days. `ops/restore.sh latest` restores into the running database; a restore test is part of the drills. An alert fires if there was no successful backup for 26 hours.

## Alternatives
* EBS snapshots — crash-consistent only, tied to one AZ and harder to test-restore.
* WAL archiving (pgBackRest / WAL-G) — point-in-time recovery, but more moving parts than this project needs.

## Consequences
+ Simple, cheap, and the restore is tested.
− Up to 24 hours of data can be lost (RPO 24 h); restore takes minutes (RTO ~10 min).
