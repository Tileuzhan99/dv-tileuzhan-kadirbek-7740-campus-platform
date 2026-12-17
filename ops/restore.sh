#!/usr/bin/env bash
# Restore PostgreSQL from a backup in Google Cloud Storage.
#
# Usage:
#   ops/restore.sh latest           restore the newest backup in BACKUP_BUCKET
#   ops/restore.sh gs://.../x.sql.gz restore a specific backup
#   ops/restore.sh --list           list available backups
#
# Runs from an operator machine with gcloud + kubectl; the SQL is piped into
# psql inside the database pod as the admin role (owner of the tables).
# Environment:
#   BACKUP_BUCKET   gs://dv-tileuzhan-kadirbek-7740-backups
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
for bin in gcloud kubectl; do command -v "$bin" >/dev/null || { log "$bin not found"; exit 2; }; done

case "$1" in
  -h|--help) usage ;;
  --list) gcloud storage ls -l "${BACKUP_BUCKET}/postgres/"; exit 0 ;;
  latest)
    src="$(gcloud storage ls "${BACKUP_BUCKET}/postgres/*.sql.gz" | sort | tail -n 1)"
    [[ -n "${src}" ]] || { log "no backups found in ${BACKUP_BUCKET}/postgres/"; exit 1; } ;;
  gs://*) src="$1" ;;
  *) usage ;;
esac

log "restoring ${src} into ${PGDATABASE} on ${NAMESPACE}/${DB_POD}"
# The admin password is read inside the pod from the mounted secret file
# (single quotes on purpose: expanded by the pod's shell, not here).
# shellcheck disable=SC2016
if ! gcloud storage cat "${src}" | gunzip | kubectl -n "${NAMESPACE}" exec -i "${DB_POD}" -- \
    sh -c 'PGPASSWORD="$(cat /run/secrets/db/admin-password)" psql -v ON_ERROR_STOP=1 -q -h 127.0.0.1 -U admin -d "$0"' "${PGDATABASE}"; then
  log "restore FAILED"; exit 1
fi
# shellcheck disable=SC2016
log "restore ok; rows in items: $(kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- \
  sh -c 'PGPASSWORD="$(cat /run/secrets/db/admin-password)" psql -tA -h 127.0.0.1 -U admin -d "$0" -c "select count(*) from items"' "${PGDATABASE}")"
