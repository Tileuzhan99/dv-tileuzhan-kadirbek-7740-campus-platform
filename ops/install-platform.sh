#!/usr/bin/env bash
# Installs the cluster add-ons with Helm: External Secrets, Traefik (the only
# LoadBalancer, ports 80/443), kube-prometheus-stack, Loki and Alloy.
# Idempotent: safe to re-run after `terraform apply`.
#
# Usage: ops/install-platform.sh GCP_PROJECT_ID
# Chart versions are pinned below; bump them in a PR.
# Exit codes: 0 ok, 1 helm/kubectl error, 2 usage error
set -euo pipefail

[[ $# -eq 1 && "$1" != -* ]] || { sed -n '2,9p' "$0"; exit 2; }
PROJECT="$1"
P="dv-tileuzhan-kadirbek-7740"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
for bin in helm kubectl; do command -v "$bin" >/dev/null || { echo "$bin not found" >&2; exit 2; }; done

ESO_VERSION="${ESO_VERSION:-0.20.4}"
TRAEFIK_VERSION="${TRAEFIK_VERSION:-37.4.0}"
KPS_VERSION="${KPS_VERSION:-79.5.0}"
LOKI_VERSION="${LOKI_VERSION:-6.46.0}"
ALLOY_VERSION="${ALLOY_VERSION:-1.4.0}"

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo add traefik https://traefik.github.io/charts >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

helm upgrade --install external-secrets external-secrets/external-secrets \
  -n external-secrets --create-namespace --version "$ESO_VERSION" --wait

helm upgrade --install traefik traefik/traefik \
  -n traefik --create-namespace --version "$TRAEFIK_VERSION" --wait \
  --set fullnameOverride="${P}-traefik" \
  --set service.type=LoadBalancer \
  --set ingressClass.name=traefik --set ingressClass.isDefaultClass=true \
  --set metrics.prometheus.serviceMonitor.enabled=false

kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  -n monitoring --version "$KPS_VERSION" --wait --timeout 10m \
  -f "${ROOT}/deploy/monitoring/kube-prometheus-stack-values.yaml"

helm upgrade --install "${P}-loki" grafana/loki -n monitoring --version "$LOKI_VERSION" --wait \
  -f "${ROOT}/deploy/logging/loki-values.yaml"
helm upgrade --install "${P}-alloy" grafana/alloy -n monitoring --version "$ALLOY_VERSION" --wait \
  -f "${ROOT}/deploy/logging/alloy-values.yaml"

kubectl kustomize "${ROOT}/deploy/monitoring" | sed "s/GCP_PROJECT_ID/${PROJECT}/g" | kubectl apply -f -
echo "platform add-ons installed. Ingress IP:"
kubectl -n traefik get svc "${P}-traefik" -o jsonpath='{.status.loadBalancer.ingress[0].ip}{"\n"}'
