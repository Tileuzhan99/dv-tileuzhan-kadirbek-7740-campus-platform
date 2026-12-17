#!/usr/bin/env bash
# Checks the password policy endpoint against the variant's rules.
# Variant: password_min_length=15, password_require_symbol=no
#
# Usage: ops/check-password-policy.sh [BASE_URL]
#   BASE_URL defaults to http://127.0.0.1:8000
# Exit codes: 0 = policy OK, 1 = a weak password passed or a strong one failed, 2 = usage/connection error
set -euo pipefail

BASE_URL="${1:-http://127.0.0.1:8000}"
if [[ "${BASE_URL}" == "-h" || "${BASE_URL}" == "--help" ]]; then
  sed -n '2,8p' "$0"; exit 0
fi
command -v curl >/dev/null || { echo "curl is required" >&2; exit 2; }
command -v jq >/dev/null || { echo "jq is required" >&2; exit 2; }

# Weak: each breaks exactly one rule of the variant policy
WEAK=(
  "Shortpass2026"          # 13 chars < 15
  "alllowercase2026abc"    # no upper case
  "ALLUPPERCASE2026ABC"    # no lower case
  "NoDigitsInThisPassword" # no digit
  "volunteershifts"        # common + no upper/digit
  "password123"            # common
)
# Strong: >= 15 chars, upper, lower, digit; no symbol needed (variant)
STRONG=(
  "VolunteerShift2026x"
  "Dv7740TileuzhanOk"
  "Kadirbek2026Shifts!"
)

check() {
  curl -fsS -X POST "${BASE_URL}/api/admin/check-password" \
    -H 'content-type: application/json' \
    -d "$(jq -cn --arg p "$1" '{password: $p}')" | jq -r '.ok'
}

curl -fsS "${BASE_URL}/healthz" >/dev/null || { echo "app not reachable at ${BASE_URL}" >&2; exit 2; }

fail=0
for p in "${WEAK[@]}"; do
  if [[ "$(check "$p")" == "true" ]]; then echo "FAIL weak password accepted: ${#p} chars"; fail=1
  else echo "ok   weak rejected (${#p} chars)"; fi
done
for p in "${STRONG[@]}"; do
  if [[ "$(check "$p")" != "true" ]]; then echo "FAIL strong password rejected: ${#p} chars"; fail=1
  else echo "ok   strong accepted (${#p} chars)"; fi
done

policy="$(curl -fsS -X POST "${BASE_URL}/api/admin/check-password" -H 'content-type: application/json' -d '{"password":"x"}')"
echo "policy: min_length=$(jq -r .min_length <<<"$policy") require_symbol=$(jq -r .require_symbol <<<"$policy")"
[[ "$(jq -r .min_length <<<"$policy")" == "15" ]] || { echo "FAIL min_length is not 15"; fail=1; }
[[ "$(jq -r .require_symbol <<<"$policy")" == "false" ]] || { echo "FAIL require_symbol is not false"; fail=1; }
exit "$fail"
