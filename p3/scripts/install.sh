#!/bin/bash
# Installs Docker, kubectl and k3d on Debian. Run as a normal user with sudo.
set -euo pipefail

ARCH=$(dpkg --print-architecture)   # amd64 / arm64, same names Docker and k8s use

# 1. Docker (official apt repo, docs.docker.com/engine/install/debian)
if ! command -v docker >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y ca-certificates curl
    sudo install -m 0755 -d /etc/apt/keyrings
    sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc
    echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
        | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    sudo usermod -aG docker "$USER"   # use docker without sudo (after re-login)
fi

# 2. kubectl (kubernetes.io/docs/tasks/tools/install-kubectl-linux)
if ! command -v kubectl >/dev/null; then
    curl -fsSLO "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/$ARCH/kubectl"
    sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm kubectl
fi

# 3. k3d (k3d.io install script)
if ! command -v k3d >/dev/null; then
    curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
fi

docker --version
kubectl version --client
k3d version
echo "Done. Log out and back in (or run 'newgrp docker') to use docker without sudo."
