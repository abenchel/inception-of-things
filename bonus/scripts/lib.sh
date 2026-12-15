#!/bin/bash
# Shared by push-repo.sh and bump.sh: reach Gitea through a port-forward and authenticate git.

CLUSTER=iot-bonus
GITEA_USER=root
REPO_NAME=playground
REPO_PATH="$GITEA_USER/$REPO_NAME"
LOCAL_PORT=13000
IN_CLUSTER_URL="http://gitea-http.gitea.svc.cluster.local:3000/$REPO_PATH.git"

export KUBECONFIG="$(k3d kubeconfig write "$CLUSTER")"

gitea_connect() {
    GITEA_PW=$(kubectl -n gitea get secret gitea-admin-secret \
        -o jsonpath='{.data.password}' | base64 -d)
    kubectl -n gitea port-forward svc/gitea-http "$LOCAL_PORT:3000" >/dev/null &
    PF_PID=$!
    WORK=$(mktemp -d)
    trap 'kill "$PF_PID" 2>/dev/null; rm -rf "$WORK"' EXIT

    API="http://localhost:$LOCAL_PORT/api/v1"
    local ok=""
    for _ in $(seq 30); do
        curl -fs -o /dev/null "http://localhost:$LOCAL_PORT/api/healthz" && { ok=1; break; }
        sleep 1
    done
    [ -n "$ok" ] || { echo "Gitea not reachable through port-forward (is it ready? make status)"; exit 1; }

    AUTH="Authorization: Basic $(printf '%s:%s' "$GITEA_USER" "$GITEA_PW" | base64 -w0)"
    URL="http://localhost:$LOCAL_PORT/$REPO_PATH.git"
}

# git and curl with the admin credentials in a header (never written to disk or to a remote URL)
git_gt() { git -c http.extraHeader="$AUTH" "$@"; }
api() { curl -fsS -H "$AUTH" -H "Content-Type: application/json" "$@"; }
