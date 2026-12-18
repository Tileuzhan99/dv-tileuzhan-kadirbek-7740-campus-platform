#!/usr/bin/env bash
# Creates/refreshes the image pull secret for ECR in the app namespace.
# ECR tokens live 12 h, so the k3s server runs this every 6 h (systemd timer)
# and CD runs it before every deploy. Uses the instance role: no keys.
#
# Usage: ops/refresh-ecr-secret.sh [NAMESPACE]
# Exit codes: 0 ok, 1 aws/kubectl error, 2 usage error
set -euo pipefail

P="dv-tileuzhan-kadirbek-7740"
NS="${1:-$P}"
[[ "$NS" != -* ]] || { sed -n '2,9p' "$0"; exit 2; }
REGION="${AWS_DEFAULT_REGION:-us-east-1}"
KUBECTL="${KUBECTL:-kubectl}"
for bin in aws jq; do command -v "$bin" >/dev/null || { echo "$bin not found" >&2; exit 2; }; done

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${ACCOUNT}.dkr.ecr.${REGION}.amazonaws.com"
$KUBECTL get namespace "$NS" >/dev/null 2>&1 || $KUBECTL create namespace "$NS"
# The token never appears on a command line: it goes through pipes only.
aws ecr get-login-password --region "$REGION" \
  | jq -Rn --arg reg "$REGISTRY" '(input) as $t | {auths: {($reg): {auth: ("AWS:" + $t | @base64)}}}' \
  | $KUBECTL -n "$NS" create secret generic "${P}-ecr" --type=kubernetes.io/dockerconfigjson \
      --from-file=.dockerconfigjson=/dev/stdin --dry-run=client -o yaml \
  | $KUBECTL apply -f - >/dev/null
echo "refreshed ${NS}/${P}-ecr for ${REGISTRY}"
