#!/bin/bash
# Removes what install.sh added: k3d clusters, k3d, Helm, and kubectl. Safe to run twice.
set -uo pipefail   # no -e: keep going if a piece is already gone

read -r -p "This deletes ALL k3d clusters, k3d, Helm, and kubectl. Continue? [y/N] " ok
[[ "$ok" == [yY] ]] || { echo "Aborted."; exit 1; }

# 1. k3d clusters first (they are Docker containers), then the binary
if command -v k3d >/dev/null; then
    k3d cluster delete --all
    sudo rm -f "$(command -v k3d)"
fi

# 2. Helm + its cache/config (chart repos added with 'helm repo add')
sudo rm -f "$(command -v helm 2>/dev/null || echo /usr/local/bin/helm)"
rm -rf ~/.cache/helm ~/.config/helm ~/.local/share/helm

# 3. kubectl, unless it is the k3s binary (a system k3s needs it: keep it)
if [ -e /usr/local/bin/kubectl ] && [ "$(readlink -f /usr/local/bin/kubectl)" != "/usr/local/bin/k3s" ]; then
    sudo rm -f /usr/local/bin/kubectl
fi
rm -rf ~/.config/k3d   # kubeconfigs written by 'k3d kubeconfig write'

echo "Clean. Docker is untouched; k3d and Helm should be removed."
