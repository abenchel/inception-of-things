#!/bin/bash
# Creates the k3d cluster, the namespaces and Argo CD. Run after install.sh (and a re-login).
set -euo pipefail

CLUSTER=iot
CONFS="$(dirname "$0")/../confs"

# Step 3: cluster (skipped if it already exists)
k3d cluster list "$CLUSTER" >/dev/null 2>&1 || k3d cluster create "$CLUSTER" -p "8888:8888@loadbalancer"

# Step 4: namespaces (create-or-keep, no error if present)
for ns in argocd dev; do
    kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

# Step 5: Argo CD (argo-cd.readthedocs.io, Getting Started)
# --server-side: the CRDs are too big for client-side apply's annotation
kubectl apply -n argocd --server-side --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
# wait on deployments, not pods: right after apply the pods may not exist yet
kubectl wait -n argocd --for=condition=Available deployment --all --timeout=300s
kubectl rollout status -n argocd statefulset/argocd-application-controller --timeout=300s

# Step 7: the Application that watches your GitHub repo (file written in step 7)
if [ -f "$CONFS/application.yaml" ]; then
    kubectl apply -n argocd -f "$CONFS/application.yaml"
else
    echo "No $CONFS/application.yaml yet, skipping (step 7)."
fi

echo "Argo CD admin password:"
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
echo "UI:  kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo "App: curl localhost:8888"
