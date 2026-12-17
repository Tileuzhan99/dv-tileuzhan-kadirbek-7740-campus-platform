#!/usr/bin/env bash
# Puts values into the Secret Manager placeholders that Terraform created.
# Values are generated here and go straight to Secret Manager: they are never
# printed, written to disk, committed or stored in the Terraform state.
#
# Usage:
#   ops/set-secrets.sh init PROJECT_ID          first time: generate every missing secret
#   ops/set-secrets.sh rotate PROJECT_ID NAME    add a new version of one secret (e.g. db-app-rw-password)
# Passwords: 24 letters/digits (>= 15, variant), no symbols needed (variant).
# Exit codes: 0 ok, 1 gcloud error, 2 usage error
set -euo pipefail

PREFIX="dv-tileuzhan-kadirbek-7740"
NAMES=(secret-key db-postgres-password db-admin-password db-app-rw-password db-app-ro-password grafana-admin-password)

usage() { sed -n '2,10p' "$0"; exit 2; }
command -v gcloud >/dev/null || { echo "gcloud not found" >&2; exit 2; }

gen_password() {
  # Upper + lower + digit guaranteed, 24 chars, passes both the app policy and passwordcheck
  # (no "tr | head" pipe: with pipefail the SIGPIPE would abort the script)
  local p
  p="$(head -c 1024 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')"
  printf 'Vs%s7' "${p:0:21}"
}
gen_secret_key() {
  local k
  k="$(head -c 1024 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')"
  printf '%s' "${k:0:48}"
}

add_version() { # project, name
  local value
  if [[ "$2" == "secret-key" ]]; then value="$(gen_secret_key)"; else value="$(gen_password)"; fi
  printf '%s' "$value" | gcloud secrets versions add "${PREFIX}-$2" --project "$1" --data-file=- --quiet >/dev/null
  echo "new version added: ${PREFIX}-$2"
}

case "${1:-}" in
  init)
    [[ $# -eq 2 ]] || usage
    for n in "${NAMES[@]}"; do
      if gcloud secrets versions list "${PREFIX}-$n" --project "$2" --filter='state=ENABLED' --format='value(name)' --limit 1 | grep -q .; then
        echo "exists, kept:          ${PREFIX}-$n"
      else
        add_version "$2" "$n"
      fi
    done ;;
  rotate)
    [[ $# -eq 3 ]] || usage
    add_version "$2" "$3" ;;
  *) usage ;;
esac
