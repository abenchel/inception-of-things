#!/bin/bash
# Step 0: installs Docker, kubectl, k3d, Helm v4 and git on Debian. Run as a normal user with sudo.
# Same as p3/scripts/install.sh, plus Helm (installs Gitea), git and openssl.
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

# 4. Helm v4 (helm.sh/docs/intro/install).
#    get-helm-4 fetches the latest v4 release and checks its SHA256.
if ! command -v helm >/dev/null || [[ "$(helm version --template '{{.Version}}')" != v4* ]]; then
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash
fi

# 5. git (push the app repo into Gitea)
#    openssl (generates the Gitea admin password)
if ! command -v git >/dev/null || ! command -v openssl >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y git openssl
fi

docker --version
kubectl version --client
k3d version
helm version
git --version
echo "Done. If Docker was just installed: log out and back in (or 'newgrp docker')."
