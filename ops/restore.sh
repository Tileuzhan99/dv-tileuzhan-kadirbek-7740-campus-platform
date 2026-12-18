#!/usr/bin/env bash
# Restore PostgreSQL from a backup in Amazon S3.
#
# Usage:
#   ops/restore.sh latest           restore the newest backup in BACKUP_BUCKET
#   ops/restore.sh s3://.../x.sql.gz restore a specific backup
#   ops/restore.sh --list           list available backups
#
# Runs on the k3s server (or a laptop) with aws cli + kubectl; the SQL is piped into
# psql inside the database pod as the admin role (owner of the tables).
# Environment:
#   BACKUP_BUCKET   s3://dv-tileuzhan-kadirbek-7740-backups
#   NAMESPACE       default: dv-tileuzhan-kadirbek-7740
#   DB_POD          default: dv-tileuzhan-kadirbek-7740-postgres-0
#   PGDATABASE      default: shifts
# Exit codes: 0 restored, 1 restore failed, 2 usage error
set -euo pipefail

PREFIX="dv-tileuzhan-kadirbek-7740"
NAMESPACE="${NAMESPACE:-${PREFIX}}"
DB_POD="${DB_POD:-${PREFIX}-postgres-0}"
PGDATABASE="${PGDATABASE:-shifts}"

usage() { sed -n '2,17p' "$0"; exit 2; }
log() { printf '%s restore: %s\n' "$(date -u +%FT%TZ)" "$*" >&2; }

[[ $# -eq 1 ]] || usage
: "${BACKUP_BUCKET:?BACKUP_BUCKET must be set}"
for bin in aws kubectl; do command -v "$bin" >/dev/null || { log "$bin not found"; exit 2; }; done

case "$1" in
  -h|--help) usage ;;
  --list) aws s3 ls "${BACKUP_BUCKET}/postgres/"; exit 0 ;;
  latest)
    name="$(aws s3 ls "${BACKUP_BUCKET}/postgres/" | awk '/\.sql\.gz$/ {print $4}' | sort | tail -n 1)"
    src="${name:+${BACKUP_BUCKET}/postgres/${name}}"
    [[ -n "${src}" ]] || { log "no backups found in ${BACKUP_BUCKET}/postgres/"; exit 1; } ;;
  s3://*) src="$1" ;;
  *) usage ;;
esac

log "restoring ${src} into ${PGDATABASE} on ${NAMESPACE}/${DB_POD}"
# The admin password is read inside the pod from the mounted secret file
# (single quotes on purpose: expanded by the pod's shell, not here).
# shellcheck disable=SC2016
if ! aws s3 cp --only-show-errors "${src}" - | gunzip | kubectl -n "${NAMESPACE}" exec -i "${DB_POD}" -- \
    sh -c 'PGPASSWORD="$(cat /run/secrets/db/admin-password)" psql -v ON_ERROR_STOP=1 -q -h 127.0.0.1 -U admin -d "$0"' "${PGDATABASE}"; then
  log "restore FAILED"; exit 1
fi
# shellcheck disable=SC2016
log "restore ok; rows in items: $(kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- \
  sh -c 'PGPASSWORD="$(cat /run/secrets/db/admin-password)" psql -tA -h 127.0.0.1 -U admin -d "$0" -c "select count(*) from items"' "${PGDATABASE}")"
