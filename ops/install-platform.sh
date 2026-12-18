#!/usr/bin/env bash
# Installs the cluster add-ons with Helm: External Secrets, kube-prometheus-stack,
# Loki and Alloy. Traefik (ingress on 80/443) is built into k3s.
# Idempotent: safe to re-run after `terraform apply`.
#
# Usage: ops/install-platform.sh
# Chart versions are pinned below; bump them in a PR.
# Exit codes: 0 ok, 1 helm/kubectl error, 2 usage error
set -euo pipefail

[[ $# -eq 0 ]] || { sed -n '2,9p' "$0"; exit 2; }
P="dv-tileuzhan-kadirbek-7740"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v kubectl >/dev/null || { echo "kubectl not found" >&2; exit 2; }
if ! command -v helm >/dev/null; then   # pinned Helm, installed once on the k3s server
  curl -fsSL https://get.helm.sh/helm-v3.19.0-linux-amd64.tar.gz | tar xz -C /tmp linux-amd64/helm
  sudo install -m 0755 /tmp/linux-amd64/helm /usr/local/bin/helm
fi

ESO_VERSION="${ESO_VERSION:-2.15.0}"
KPS_VERSION="${KPS_VERSION:-96.8.1}"
LOKI_VERSION="${LOKI_VERSION:-7.7.0}"
ALLOY_VERSION="${ALLOY_VERSION:-1.17.0}"

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

helm upgrade --install external-secrets external-secrets/external-secrets \
  -n external-secrets --create-namespace --version "$ESO_VERSION" --wait

# k3s Traefik: 2 replicas on different nodes (see deploy/ingress/traefik-config.yaml)
kubectl apply -f "${ROOT}/deploy/ingress/traefik-config.yaml"

kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
# Grafana needs its admin Secret before it can start: sync it from SSM first
kubectl apply -f "${ROOT}/deploy/monitoring/grafana-secrets.yaml"
kubectl -n monitoring wait externalsecret/"${P}-grafana" --for=condition=Ready --timeout=120s
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  -n monitoring --version "$KPS_VERSION" --wait --timeout 10m \
  -f "${ROOT}/deploy/monitoring/kube-prometheus-stack-values.yaml"

helm upgrade --install "${P}-loki" grafana/loki -n monitoring --version "$LOKI_VERSION" --wait \
  -f "${ROOT}/deploy/logging/loki-values.yaml"
helm upgrade --install "${P}-alloy" grafana/alloy -n monitoring --version "$ALLOY_VERSION" --wait \
  -f "${ROOT}/deploy/logging/alloy-values.yaml"

kubectl kustomize "${ROOT}/deploy/monitoring" | kubectl apply -f -
echo "platform add-ons installed"
kubectl -n monitoring get pods
