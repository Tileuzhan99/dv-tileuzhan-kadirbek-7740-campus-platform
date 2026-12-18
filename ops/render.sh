#!/usr/bin/env bash
# Renders the Kubernetes manifests for a given project and image tag.
#
# Usage: ops/render.sh AWS_ACCOUNT_ID IMAGE_TAG [GIT_SHA] > rendered.yaml
#   IMAGE_TAG is the git SHA (CD on main) or the semver tag (release), never "latest".
# Exit codes: 0 ok, 2 usage error
set -euo pipefail

[[ $# -ge 2 && "$1" != -* ]] || { sed -n '2,6p' "$0"; exit 2; }
account="$1" tag="$2" sha="${3:-$2}"
[[ "${tag}" != "latest" ]] || { echo "refusing to deploy the 'latest' tag" >&2; exit 2; }
command -v kubectl >/dev/null || { echo "kubectl not found" >&2; exit 2; }

root="$(cd "$(dirname "$0")/.." && pwd)"
kubectl kustomize --load-restrictor LoadRestrictionsNone "${root}/k8s/overlays/prod" \
  | sed -e "s/AWS_ACCOUNT_ID/${account}/g" -e "s/IMAGE_TAG/${tag}/g" -e "s/GIT_SHA_VALUE/${sha}/g"
