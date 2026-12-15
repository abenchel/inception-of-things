#!/bin/bash
# Runs in the VM as root. Ubuntu (VirtualBox box) or Fedora (libvirt box).
set -e
export PATH="$PATH:/usr/local/bin"
NODE_IP=192.168.56.110

if command -v dnf >/dev/null 2>&1; then
  # Fedora: same network fixes as p1/scripts/base.sh
  # Vagrant may leave the private interface on DHCP: set the fixed address ourselves.
  if ! ip -o -4 addr show | grep -q " ${NODE_IP}/"; then
    DEV=$(ip -o -4 addr show | awk '$4 ~ /^192\.168\.56\./ {print $2; exit}')
    CONN=$(nmcli -g GENERAL.CONNECTION device show "$DEV")
    nmcli connection modify "$CONN" ipv4.method manual ipv4.addresses "${NODE_IP}/24" ipv4.never-default yes
    nmcli connection up "$CONN"
  fi
  # The 192.168.56.x interface must never be the default route (internet goes through NAT).
  restorecon -R /etc/NetworkManager/system-connections || true
  for DEV in $(ip -o -4 addr show | awk '$4 ~ /^192\.168\.56\./ {print $2}'); do
    CONN=$(nmcli -g GENERAL.CONNECTION device show "$DEV" || true)
    if [ -n "$CONN" ] && [ "$CONN" != "--" ]; then
      nmcli connection modify "$CONN" ipv4.never-default yes || true
      nmcli connection up "$CONN" || true
    fi
    ip route del default dev "$DEV" || true
  done
  dnf -y install curl iptables-nft
  systemctl disable --now firewalld || true   # K3s needs firewalld off
else
  apt-get update -y && apt-get install -y curl
fi

IFACE=$(ip -o -4 addr show | grep " ${NODE_IP}/" | awk '{print $2}')
test -n "$IFACE"

if ! command -v k3s >/dev/null 2>&1; then
  export INSTALL_K3S_EXEC="--node-ip=${NODE_IP} --flannel-iface=${IFACE} --write-kubeconfig-mode=644"
  curl -sfL https://get.k3s.io | sh -
fi

grep -q "alias k=" /home/vagrant/.bashrc 2>/dev/null || echo "alias k='kubectl'" >> /home/vagrant/.bashrc

until kubectl get nodes 2>/dev/null | grep -q " Ready "; do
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
echo "Ready: curl -H 'Host: app1.com' ${NODE_IP}"
