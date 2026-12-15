#!/bin/bash
# K3s worker (agent) install. Uses the real token uploaded to /tmp/k3s-node-token.
# No `set -x` here, so the token is never printed in the logs.
# Environment: SERVER_IP, WORKER_IP
set -eu
export PATH="$PATH:/usr/local/bin"

if command -v k3s >/dev/null 2>&1; then
  echo "K3s already installed, skipping."
  exit 0
fi

IFACE=$(ip -o -4 addr show | grep "${WORKER_IP}/" | awk '{print $2}')
test -n "$IFACE"

if [ ! -s /tmp/k3s-node-token ]; then
  echo "ERROR: no K3s token received. Is the server (mben-jadS) running?" >&2
  exit 1
fi
TOKEN=$(tr -d '\r\n' < /tmp/k3s-node-token)

# Wait for the server to answer on 6443 (up to ~15 minutes)
READY=0
for i in $(seq 1 180); do  # up to 15 min (QEMU emulation is slow)
  if curl -sk --max-time 3 "https://${SERVER_IP}:6443/ping" | grep -q pong; then
    READY=1
    break
  fi
  echo "Waiting for K3s server... ($i/180)"
  sleep 5
done
test "$READY" = "1"

curl -sfL https://get.k3s.io | \
  K3S_URL="https://${SERVER_IP}:6443" \
  K3S_TOKEN="$TOKEN" \
  INSTALL_K3S_EXEC="agent --node-ip ${WORKER_IP} --flannel-iface $IFACE" \
  sh -

# Don't leave the token lying around in /tmp
rm -f /tmp/k3s-node-token
