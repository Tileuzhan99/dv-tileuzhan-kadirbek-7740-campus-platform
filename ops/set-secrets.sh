#!/usr/bin/env bash
# Puts values into the SSM Parameter Store placeholders that Terraform created.
# Values are generated here and go straight to SSM (SecureString): they are never
# printed, written to disk, committed or stored in the Terraform state.
#
# Usage:
#   ops/set-secrets.sh init           first time: generate every secret still holding the placeholder
#   ops/set-secrets.sh rotate NAME    new value for one secret, e.g. db-app-rw-password
# Passwords: 24 letters/digits (>= 15, variant), no symbols needed (variant).
# Exit codes: 0 ok, 1 aws error, 2 usage error
set -euo pipefail

PREFIX="dv-tileuzhan-kadirbek-7740"
NAMES=(secret-key db-postgres-password db-admin-password db-app-rw-password db-app-ro-password grafana-admin-password)
PLACEHOLDER="PLACEHOLDER-set-by-ops-set-secrets"

usage() { sed -n '2,10p' "$0"; exit 2; }
command -v aws >/dev/null || { echo "aws cli not found" >&2; exit 2; }

random_alnum() { # $1 = length (no "tr | head" pipe: with pipefail the SIGPIPE would abort)
  local s
  s="$(head -c 2048 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9')"
  printf '%s' "${s:0:$1}"
}
# Upper + lower + digit guaranteed; never contains a role name (passwordcheck rule)
gen_password() { printf 'Vs%s7' "$(random_alnum 21)"; }

put() { # name
  local value
  if [[ "$1" == "secret-key" ]]; then value="$(random_alnum 48)"; else value="$(gen_password)"; fi
  aws ssm put-parameter --name "/${PREFIX}/$1" --type SecureString --overwrite \
    --value "$value" --output text --query Version >/dev/null
  echo "new value stored: /${PREFIX}/$1"
}

case "${1:-}" in
  init)
    [[ $# -eq 1 ]] || usage
    for n in "${NAMES[@]}"; do
      current="$(aws ssm get-parameter --name "/${PREFIX}/$n" --with-decryption --query Parameter.Value --output text)"
      if [[ "$current" == "$PLACEHOLDER" ]]; then put "$n"; else echo "already set, kept: /${PREFIX}/$n"; fi
    done ;;
  rotate)
    [[ $# -eq 2 ]] || usage
    put "$2" ;;
  *) usage ;;
esac
