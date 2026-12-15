#!/bin/bash
# Creates the private Gitea repo root/playground, pushes the app manifest into it,
# and gives Argo CD the credentials to read it.
set -euo pipefail

BONUS="$(cd "$(dirname "$0")/.." && pwd)"
source "$BONUS/scripts/lib.sh"
gitea_connect

# 1. Create the repo (private) if it doesn't exist yet
if ! api -o /dev/null "$API/repos/$REPO_PATH" 2>/dev/null; then
    api -o /dev/null -X POST "$API/user/repos" \
        -d "{\"name\":\"$REPO_NAME\",\"private\":true,\"default_branch\":\"main\"}"
    echo "Created Gitea repo $REPO_PATH (private)."
fi

# 2. Push the manifest, only if the repo is still empty
if git_gt ls-remote "$URL" 2>/dev/null | grep -q .; then
    echo "Gitea repo $REPO_PATH already has commits: leaving it as is."
else
    cp "$BONUS/confs/app/deployment.yaml" "$WORK/"
    git -C "$WORK" init -q -b main
    git -C "$WORK" add deployment.yaml
    git -C "$WORK" -c user.name=root -c user.email=root@gitea.localhost commit -q -m "playground v1"
    git_gt -C "$WORK" push -q "$URL" main
    echo "Pushed deployment.yaml to Gitea repo $REPO_PATH."
fi

# 3. Argo CD reads private repos with a Secret labelled "repository". Its url must match repoURL
#    in application.yaml. Kept out of confs/ because it contains the password.
kubectl -n argocd create secret generic gitea-playground-repo \
    --from-literal=type=git \
    --from-literal=url="$IN_CLUSTER_URL" \
    --from-literal=username="$GITEA_USER" \
    --from-literal=password="$GITEA_PW" \
    --dry-run=client -o yaml \
  | kubectl label --local -f - argocd.argoproj.io/secret-type=repository -o yaml \
  | kubectl apply -f -
