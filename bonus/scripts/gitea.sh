#!/bin/bash
set -euo pipefail

CLUSTER=iot-bonus
NS=gitea
CHART_VERSION=12.7.0 
BONUS="$(cd "$(dirname "$0")/.." && pwd)"
echo BONUS: "$BONUS"

export KUBECONFIG="$(k3d kubeconfig write "$CLUSTER")"

if ! kubectl -n "$NS" get secret gitea-admin-secret >/dev/null 2>&1; then
    kubectl -n "$NS" create secret generic gitea-admin-secret \
        --from-literal=username=root \
        --from-literal=password="$(openssl rand -hex 16)"
fi

helm repo add gitea-charts https://dl.gitea.com/charts/ >/dev/null 2>&1 || true
helm repo update gitea-charts
helm upgrade --install gitea gitea-charts/gitea \
    --version "$CHART_VERSION" \
    --namespace "$NS" \
    -f "$BONUS/confs/gitea-values.yaml" \
    --timeout 10m

echo "Waiting for Gitea..."
kubectl rollout status -n "$NS" deployment/gitea --timeout=10m
