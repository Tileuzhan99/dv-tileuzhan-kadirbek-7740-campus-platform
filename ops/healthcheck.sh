#!/usr/bin/env bash
# Health check of the running service (and, if kubectl is available, the cluster).
#
# Usage: ops/healthcheck.sh BASE_URL       e.g. ops/healthcheck.sh http://34.1.2.3
# Checks: /healthz = 200, /readyz = 200 (DB + storage), /metrics has db_up 1,
#         and with kubectl: all pods in the namespace Running/Completed.
# Exit codes: 0 healthy, 1 unhealthy, 2 usage error
set -euo pipefail

[[ $# -eq 1 && "$1" != -* ]] || { sed -n '2,7p' "$0"; exit 2; }
BASE_URL="${1%/}"
NAMESPACE="${NAMESPACE:-dv-tileuzhan-kadirbek-7740}"
fail=0

check() { # name, command...
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok   ${name}"; else echo "FAIL ${name}"; fail=1; fi
}

check "liveness  ${BASE_URL}/healthz" curl -fsS --max-time 5 "${BASE_URL}/healthz"
check "readiness ${BASE_URL}/readyz" curl -fsS --max-time 5 "${BASE_URL}/readyz"
check "metrics   db_up == 1" sh -c "curl -fsS --max-time 5 '${BASE_URL}/metrics' | grep -qx 'db_up 1.0'"

if command -v kubectl >/dev/null && kubectl version --request-timeout=5s >/dev/null 2>&1; then
  bad="$(kubectl -n "${NAMESPACE}" get pods --no-headers 2>/dev/null | awk '$3!="Running" && $3!="Completed" && $3!="Terminating"{print $1" "$3}')"
  if [[ -z "${bad}" ]]; then echo "ok   pods in ${NAMESPACE}"; else echo "FAIL pods: ${bad}"; fail=1; fi
fi

exit "${fail}"
