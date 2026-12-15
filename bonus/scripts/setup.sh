#!/bin/bash
set -euo pipefail

CLUSTER=iot-bonus
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
CONFS="$(cd "$SCRIPTS/../confs" && pwd)"
GITEA_PORT="${GITEA_PORT:-8080}"

if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
    k3d cluster create "$CLUSTER" \
        -p "8888:8888@loadbalancer" \
        -p "$GITEA_PORT:80@loadbalancer" \
        --wait
fi

export KUBECONFIG="$(k3d kubeconfig write "$CLUSTER")"
kubectl cluster-info | head -1

for ns in argocd dev gitea; do
    kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

ARGOCD_VERSION=v3.6.4
kubectl apply -n argocd --server-side --force-conflicts \
    -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
kubectl wait -n argocd --for=condition=Available deployment --all --timeout=300s
kubectl rollout status -n argocd statefulset/argocd-application-controller --timeout=300s

bash "$SCRIPTS/gitea.sh"

bash "$SCRIPTS/push-repo.sh"

kubectl apply -n argocd -f "$CONFS/application.yaml"
echo "Waiting for Argo CD to sync the app from Gitea..."
for _ in $(seq 60); do
    [ "$(kubectl -n argocd get application playground -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null)" = "Synced/Healthy" ] && break
    sleep 5
done
kubectl -n argocd get application playground

echo
echo "Lab ready. Namespaces:"
kubectl get ns argocd dev gitea
echo "Gitea  : http://gitea.localhost:$GITEA_PORT  user root, password: make gitea-password"
echo "Argo CD: make argocd-ui -> https://localhost:8443  user admin, password: make argocd-password"
echo "App    : curl localhost:8888"
