#!/usr/bin/env bash
# PostgreSQL backup to Amazon S3.
#
# Usage:
#   ops/backup.sh            dump + upload (needs pg_dump and aws)
#   ops/backup.sh dump DIR   only dump into DIR   (step 1 in the CronJob, postgres image)
#   ops/backup.sh upload DIR only upload DIR/*   (step 2 in the CronJob, aws-cli image)
#
# Environment:
#   PGHOST PGPORT PGDATABASE PGUSER    connection (libpq variables)
#   PGPASSWORD or PGPASSWORD_FILE      password (file = mounted Kubernetes Secret)
#   BACKUP_BUCKET                      e.g. s3://dv-tileuzhan-kadirbek-7740-backups
# AWS credentials come from the instance role (LabInstanceProfile) via IMDSv2: no keys.
# Schedule: variant backup_cron_utc = "44 2 * * *"; retention 7 days is a
# lifecycle rule on the bucket (Terraform), not in this script.
# Exit codes: 0 ok, 1 dump/upload failed, 2 usage error
set -euo pipefail

usage() { sed -n '2,16p' "$0"; exit 2; }
log() { printf '%s backup: %s\n' "$(date -u +%FT%TZ)" "$*" >&2; }

load_password() {
  if [[ -n "${PGPASSWORD_FILE:-}" ]]; then
    PGPASSWORD="$(tr -d '\r\n' < "${PGPASSWORD_FILE}")"
    export PGPASSWORD
  fi
}

do_dump() {
  local dir="$1"
  : "${PGDATABASE:?PGDATABASE must be set}"
  command -v pg_dump >/dev/null || { log "pg_dump not found"; exit 1; }
  load_password
  mkdir -p "${dir}"
  local file
  file="${dir}/${PGDATABASE}-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
  log "dumping ${PGDATABASE}@${PGHOST:-localhost} -> ${file}"
  # --clean --if-exists: restore drops and recreates objects; owner stays admin
  if ! pg_dump --clean --if-exists --no-privileges | gzip -9 > "${file}"; then
    log "pg_dump failed"; rm -f "${file}"; exit 1
  fi
  gzip -t "${file}" || { log "archive is corrupt"; exit 1; }
  log "dump ok ($(du -h "${file}" | cut -f1))"
}

do_upload() {
  local dir="$1"
  : "${BACKUP_BUCKET:?BACKUP_BUCKET must be set, e.g. s3://bucket}"
  command -v aws >/dev/null || { log "aws cli not found"; exit 1; }
  shopt -s nullglob
  local files=("${dir}"/*.sql.gz)
  (( ${#files[@]} > 0 )) || { log "nothing to upload in ${dir}"; exit 1; }
  for f in "${files[@]}"; do
    log "uploading $(basename "$f") -> ${BACKUP_BUCKET}/postgres/"
    aws s3 cp --only-show-errors "$f" "${BACKUP_BUCKET}/postgres/" || { log "upload failed"; exit 1; }
  done
  log "upload ok"
}

case "${1:-all}" in
  -h|--help) usage ;;
  dump)   [[ $# -eq 2 ]] || usage; do_dump "$2" ;;
  upload) [[ $# -eq 2 ]] || usage; do_upload "$2" ;;
  all)
    tmp="$(mktemp -d)"; trap 'rm -rf "${tmp}"' EXIT
    do_dump "${tmp}"; do_upload "${tmp}" ;;
  *) usage ;;
esac
