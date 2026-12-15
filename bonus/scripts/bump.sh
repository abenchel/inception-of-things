#!/bin/bash
# Step 7 helper: changes the app version IN THE LOCAL GITEA (a real git commit + push),
# then shows Argo CD deploying it. Usage: bump.sh v2   (or v1 to go back)
# Doing the same edit by hand in the Gitea web UI is the "manual" version of the demo.
set -euo pipefail

V="${1:?usage: bump.sh v1|v2}"
[[ "$V" =~ ^v[0-9]+$ ]] || { echo "version must look like v1, v2..."; exit 1; }

BONUS="$(cd "$(dirname "$0")/.." && pwd)"
source "$BONUS/scripts/lib.sh"
gitea_connect

git_gt clone -q "$URL" "$WORK/repo"
sed -i -E "s#(wil42/playground:)v[0-9]+#\1$V#" "$WORK/repo/deployment.yaml"
if git -C "$WORK/repo" diff --quiet; then
    echo "Gitea already has $V. Nothing to push."
else
    git -C "$WORK/repo" -c user.name=root -c user.email=root@gitea.localhost \
        commit -q -am "playground $V"
    git_gt -C "$WORK/repo" push -q origin HEAD
    echo "Pushed $V to Gitea ($(git -C "$WORK/repo" rev-parse --short HEAD))."
fi

kubectl -n argocd annotate application playground argocd.argoproj.io/refresh=normal --overwrite >/dev/null

echo "Waiting for Argo CD to deploy $V..."
for _ in $(seq 120); do
    kubectl -n dev get deployment playground -o jsonpath='{..image}' 2>/dev/null | grep -q ":$V$" && break
    sleep 3
done
kubectl -n dev rollout status deployment/playground --timeout=180s
kubectl -n argocd get application playground
echo "curl localhost:8888 ->"
for _ in $(seq 10); do
    curl -fs localhost:8888 && break
    sleep 1
done
echo
