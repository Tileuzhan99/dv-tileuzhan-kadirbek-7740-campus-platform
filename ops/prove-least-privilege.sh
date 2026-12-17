#!/usr/bin/env bash
# Proves the role model and the password policy on a running PostgreSQL.
# Every check is a command that MUST fail (or succeed) as the role says.
#
# Usage: ops/prove-least-privilege.sh
# Environment: PGHOST PGPORT PGDATABASE, and RW_PW RO_PW ADMIN_PW (or *_FILE)
# Exit codes: 0 all checks as expected, 1 a privilege is wrong, 2 usage error
set -euo pipefail

[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && { sed -n '2,8p' "$0"; exit 0; }
command -v psql >/dev/null || { echo "psql not found" >&2; exit 2; }
for v in RW_PW RO_PW ADMIN_PW; do
  f="${v}_FILE"; [[ -n "${!f:-}" ]] && printf -v "$v" '%s' "$(tr -d '\r\n' < "${!f}")"
  [[ -n "${!v:-}" ]] || { echo "${v} or ${v}_FILE must be set" >&2; exit 2; }
done
fail=0

# shellcheck disable=SC2329  # called through expect_ok / expect_fail
as() { local user="$1" pw="$2"; shift 2; PGPASSWORD="$pw" psql -v ON_ERROR_STOP=1 -qtA -U "$user" -c "$*"; }
expect_ok()   { if "$@" >/dev/null 2>&1; then echo "ok   allowed: ${*:4}"; else echo "FAIL should be allowed: ${*:4}"; fail=1; fi; }
expect_fail() { if "$@" >/dev/null 2>&1; then echo "FAIL should be denied: ${*:4}"; fail=1; else echo "ok   denied:  ${*:4}"; fi; }

expect_ok   as app_ro "$RO_PW"    "SELECT count(*) FROM items"
expect_fail as app_ro "$RO_PW"    "INSERT INTO items(title, description) VALUES ('x', '')"
expect_ok   as app_rw "$RW_PW"    "INSERT INTO items(title, description) VALUES ('least-privilege check', '')"
expect_ok   as app_rw "$RW_PW"    "DELETE FROM items WHERE title = 'least-privilege check'"
expect_fail as app_rw "$RW_PW"    "DROP TABLE items"
expect_fail as app_rw "$RW_PW"    "CREATE TABLE hack(id int)"
expect_fail as app_rw "$RW_PW"    "ALTER ROLE app_rw PASSWORD 'Short2026Ab'"
expect_fail as admin  "$ADMIN_PW" "ALTER ROLE admin PASSWORD 'Short2026Ab'"   # 11 chars < 15: passwordcheck
expect_ok   as admin  "$ADMIN_PW" "ALTER ROLE admin PASSWORD '${ADMIN_PW}'"   # the current (policy-compliant) one
exit "${fail}"
