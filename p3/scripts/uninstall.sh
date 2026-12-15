#!/bin/bash
# Removes everything install.sh added: k3d clusters, k3d, kubectl, Docker. Safe to run twice.
set -uo pipefail   # no -e: keep going if a piece is already gone

# 1. k3d clusters first (they are Docker containers), then the binary
if command -v k3d >/dev/null; then
    k3d cluster delete --all
    sudo rm -f "$(command -v k3d)"
fi

# 2. kubectl + its config (cluster credentials k3d wrote)
sudo rm -f /usr/local/bin/kubectl
rm -rf ~/.kube

# 3. Docker (docs.docker.com/engine/install/debian/#uninstall-docker-engine)
sudo apt-get purge -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin \
    docker-compose-plugin docker-ce-rootless-extras 2>/dev/null
sudo apt-get autoremove -y
sudo rm -rf /var/lib/docker /var/lib/containerd ~/.docker   # images, containers, volumes
sudo rm -f /etc/apt/sources.list.d/docker.list /etc/apt/sources.list.d/docker.sources \
    /etc/apt/keyrings/docker.asc
sudo gpasswd -d "$USER" docker 2>/dev/null
sudo groupdel docker 2>/dev/null
sudo apt-get update

echo "Clean. Check: command -v docker kubectl k3d  (should print nothing)"
