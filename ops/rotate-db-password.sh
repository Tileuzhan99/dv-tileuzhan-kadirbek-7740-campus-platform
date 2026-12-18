#!/usr/bin/env bash
# Rotates the password of a PostgreSQL application role end to end:
#   1. new value in SSM (ops/set-secrets.sh rotate)
#   2. External Secrets is told to sync now (instead of waiting up to 1 min)
#   3. ALTER ROLE inside the database (as the postgres superuser; the new
#      password goes through a pipe, never on a command line)
#   4. rolling restart of the app (it reads the password file at start)
#   5. health check
#
# Usage: ops/rotate-db-password.sh app_rw|app_ro
# Exit codes: 0 rotated, 1 a step failed, 2 usage error
set -euo pipefail

P="dv-tileuzhan-kadirbek-7740"
NS="${NAMESPACE:-$P}"
ROLE="${1:-}"
case "$ROLE" in app_rw|app_ro) ;; *) sed -n '2,11p' "$0"; exit 2 ;; esac
NAME="db-${ROLE//_/-}-password"          # db-app-rw-password
KEY="${ROLE//_/-}-password"              # app-rw-password (key in the db Secret)
HERE="$(cd "$(dirname "$0")" && pwd)"
log() { printf '%s rotate: %s\n' "$(date -u +%FT%TZ)" "$*"; }

secret_value() { kubectl -n "$NS" get secret "${P}-db-secrets" -o "jsonpath={.data.${KEY}}"; }

before="$(secret_value)"
log "1/5 new value for /${P}/${NAME} in SSM"
"$HERE/set-secrets.sh" rotate "$NAME"

log "2/5 External Secrets: sync now"
for es in "${P}-db-secrets" "${P}-app-secrets"; do
  kubectl -n "$NS" annotate externalsecret "$es" force-sync="$(date +%s)" --overwrite >/dev/null
done
for _ in $(seq 30); do [[ "$(secret_value)" != "$before" ]] && break; sleep 2; done
[[ "$(secret_value)" != "$before" ]] || { log "Kubernetes Secret did not change"; exit 1; }

log "3/5 ALTER ROLE ${ROLE} in PostgreSQL"
# shellcheck disable=SC2016
secret_value | base64 -d \
  | { IFS= read -r pw || [[ -n "$pw" ]]; printf "ALTER ROLE %s PASSWORD '%s';\n" "$ROLE" "$pw"; } \
  | kubectl -n "$NS" exec -i "${P}-postgres-0" -c postgres -- \
      sh -c 'PGPASSWORD="$(cat /run/secrets/db/postgres-password)" psql -v ON_ERROR_STOP=1 -q -h 127.0.0.1 -U postgres -d postgres'

if [[ "$ROLE" == "app_rw" ]]; then
  log "4/5 rolling restart of the app"
  kubectl -n "$NS" rollout restart deploy/"${P}-app" >/dev/null
  kubectl -n "$NS" rollout status deploy/"${P}-app" --timeout=300s
else
  log "4/5 app_ro: restarting the database exporter"
  kubectl -n "$NS" rollout restart statefulset/"${P}-postgres" >/dev/null
  kubectl -n "$NS" rollout status statefulset/"${P}-postgres" --timeout=300s
fi

log "5/5 health check"
NAMESPACE="$NS" "$HERE/healthcheck.sh" "http://127.0.0.1"
log "done: ${ROLE} has a new password"
