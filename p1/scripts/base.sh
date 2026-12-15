#!/bin/bash
# Base setup for both machines (Fedora).
# Expects conf/00-vagrant-hardening.conf to be uploaded to /tmp by the Vagrantfile.
# Environment: NODE_IP (this machine's 192.168.56.x address)
set -eux

# Some Vagrant versions (2.3.x, e.g. Debian's, with libvirt) do not apply the private IP on
# recent Fedora: the interface keeps a DHCP address instead. Set the fixed address ourselves.
if ! ip -o -4 addr show | grep -q " ${NODE_IP}/"; then
  DEV=$(ip -o -4 addr show | awk '$4 ~ /^192\.168\.56\./ {print $2; exit}')
  CONN=$(nmcli -g GENERAL.CONNECTION device show "$DEV")
  nmcli connection modify "$CONN" ipv4.method manual ipv4.addresses "${NODE_IP}/24" ipv4.never-default yes
  nmcli connection up "$CONN"
fi

# Fedora gives the host-only interface (192.168.56.x) its own default route,
# with a lower metric than the NAT one, so internet traffic (dnf, curl) goes
# nowhere. Make that connection never be a default route. The NAT interface
# (VirtualBox 10.0.2.x, libvirt 192.168.121.x) keeps its default route.
# Vagrant writes the host-only connection file through /tmp, so with SELinux it keeps a /tmp
# label and NetworkManager may not save changes to it ("Permission denied"): relabel it first.
restorecon -R /etc/NetworkManager/system-connections || true
for DEV in $(ip -o -4 addr show | awk '$4 ~ /^192\.168\.56\./ {print $2}'); do
  if command -v nmcli >/dev/null 2>&1; then
    CONN=$(nmcli -g GENERAL.CONNECTION device show "$DEV" || true)
    if [ -n "$CONN" ] && [ "$CONN" != "--" ]; then
      nmcli connection modify "$CONN" ipv4.never-default yes || true
      nmcli connection up "$CONN" || true
    fi
  fi
  # Immediate effect, even if NetworkManager did not handle it
  ip route del default dev "$DEV" || true
done

# Pure QEMU emulation (libvirt on an arm64 Linux VM, no KVM): the first boot is so slow that
# systemd gives up waiting for the disks (90 s) and skips the fstab mounts (/var, /home,
# /boot/efi). Mount them now, and let later boots wait longer.
if [ "$(systemd-detect-virt || true)" = "qemu" ]; then
  mount -a
  mkdir -p /etc/systemd/system.conf.d
  printf '[Manager]\nDefaultDeviceTimeoutSec=600s\n' > /etc/systemd/system.conf.d/90-slow-disks.conf
fi

# Update Fedora packages. Skipped under pure QEMU emulation (libvirt on an arm64
# Linux VM, no KVM): it would take hours there, and K3s does not need it.
if [ "$(systemd-detect-virt || true)" != "qemu" ]; then
  dnf -y upgrade
fi

# Install SSH server and basic networking tools
dnf -y install openssh-server curl iproute iptables-nft

# K3s needs firewalld off (not installed on every image, hence || true)
systemctl disable --now firewalld || true

# Configure SSH
mkdir -p /etc/ssh/sshd_config.d
install -m 644 /tmp/00-vagrant-hardening.conf /etc/ssh/sshd_config.d/00-vagrant-hardening.conf
restorecon -R /etc/ssh/sshd_config.d || true
rm -f /tmp/00-vagrant-hardening.conf

# Validate and restart SSH
sshd -t
systemctl enable sshd
systemctl restart sshd