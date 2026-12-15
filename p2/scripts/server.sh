#!/bin/bash
set -e

apt-get update -y && apt-get install -y curl

export INSTALL_K3S_EXEC="--node-ip=192.168.56.110 --write-kubeconfig-mode=644"
curl -sfL https://get.k3s.io | sh -

echo "alias k='kubectl'" >> /home/vagrant/.bashrc

until kubectl get nodes | grep -q " Ready "; do
  sleep 2
done

# The YAMLs use paulbouwer/hello-kubernetes:1.10, which is amd64-only.
# On arm64 (Apple Silicon) we swap to 1.11, the first multi-arch tag (amd64 + arm64).
# The files themselves stay untouched, so amd64 behaves exactly as before.
if [ "$(uname -m)" = "aarch64" ]; then
  fix_image() { sed 's|hello-kubernetes:1.10|hello-kubernetes:1.11|' "$1"; }
else
  fix_image() { cat "$1"; }
fi

for f in app1 app2 app3 ingress; do
  fix_image "/vagrant/confs/$f.yaml" | kubectl apply -f -
done


timeout 300 sh -c 'until kubectl -n kube-system get deploy traefik >/dev/null 2>&1; do sleep 5; done'
kubectl -n kube-system rollout status deploy/traefik --timeout=300s
kubectl wait --for=condition=available deploy --all --timeout=300s
echo "Ready: curl -H 'Host: app1.com' 192.168.56.110"
