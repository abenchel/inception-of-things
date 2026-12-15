#!/bin/bash
# p2/scripts/install.sh — runs in the Debian VM (make install), as a normal user with sudo.
# Installs everything `make up` needs: KVM + libvirt + QEMU, Vagrant and the vagrant-libvirt plugin.
# Safe to run again: what is already there is skipped.
#
# Why libvirt and not VirtualBox (see README, "Ce qui a changé"):
#   - VirtualBox inside the VirtualBox Debian VM: K3s makes the guest so slow that SSH dies.
#   - KVM inside a VirtualBox Debian VM: VirtualBox 7.2 crashes (Guru Meditation, nested paging).
#   - KVM inside a QEMU/KVM Debian VM: works. VirtualBox and KVM cannot share VT-x, so
#     VirtualBox's kernel modules are kept out of the way here.
set -euo pipefail

die()  { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

. /etc/os-release
case "${ID:-}${ID_LIKE:-}" in
    *debian*|*ubuntu*) ;;
    *) die "Debian/Ubuntu only (found: ${PRETTY_NAME:-unknown})." ;;
esac
[ "$(id -u)" -ne 0 ] || die "run it as your normal user (it calls sudo itself), not as root."
ARCH=$(dpkg --print-architecture)

# 1. Hardware virtualization. Without vmx/svm, KVM cannot start and libvirt would fall back to
#    pure software emulation (works on arm64 Macs, far too slow for K3s on amd64).
if ! grep -qE '\b(vmx|svm)\b' /proc/cpuinfo; then
    [ "$ARCH" = arm64 ] || die "no VT-x/AMD-V in this VM. Run it with nested virtualization (QEMU: -cpu host; see README)."
    echo "WARNING: no KVM (arm64 without nested virt): software emulation, very slow."
fi

# 2. Resources: the K3s VM takes 2 GB RAM and 2 vCPUs.
MEM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
[ "$MEM_MB" -ge 3000 ] || echo "WARNING: only ${MEM_MB} MiB RAM. The K3s VM needs 2 GiB; give this VM at least 3.5 GiB."
[ "$(nproc)" -ge 2 ] || echo "WARNING: only $(nproc) CPU. Give this VM at least 2 (better 4)."

# 3. VirtualBox modules hold VT-x and block KVM ("kvm: enabling virtualization failed").
#    Unload them now and keep them from loading at boot.
if lsmod | grep -qE '^vbox(drv|netflt|netadp)'; then
    info "Unloading VirtualBox modules (they block KVM)..."
    sudo systemctl stop vboxdrv 2>/dev/null || true
    sudo modprobe -r vboxnetadp vboxnetflt vboxdrv \
        || die "could not unload VirtualBox modules (a VirtualBox VM is running?). Stop it, or reboot after this script."
fi
if systemctl list-unit-files vboxdrv.service >/dev/null 2>&1; then
    sudo systemctl disable vboxdrv 2>/dev/null || true
fi
printf 'blacklist vboxdrv\nblacklist vboxnetflt\nblacklist vboxnetadp\n' \
    | sudo tee /etc/modprobe.d/no-virtualbox-use-kvm.conf >/dev/null
# An older install.sh blacklisted KVM for VirtualBox: undo that.
sudo rm -f /etc/modprobe.d/blacklist-kvm-for-virtualbox.conf

# 4. Packages: QEMU/KVM, libvirt, and what the vagrant-libvirt plugin needs to build.
info "Installing QEMU, libvirt and build tools..."
QEMU_PKGS="qemu-system-x86 qemu-utils"
[ "$ARCH" = arm64 ] && QEMU_PKGS="qemu-system-arm qemu-efi-aarch64 qemu-utils"
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates curl gpg make rsync \
    $QEMU_PKGS libvirt-daemon-system libvirt-dev dnsmasq-base ebtables \
    gcc ruby-dev libxml2-dev libxslt1-dev zlib1g-dev pkg-config

# 5. Load KVM (needs the VirtualBox modules gone, step 3).
if [ -e /sys/module/kvm_intel ] || [ -e /sys/module/kvm_amd ] || [ "$ARCH" = arm64 ]; then :; else
    sudo modprobe kvm_intel 2>/dev/null || sudo modprobe kvm_amd 2>/dev/null || true
fi
[ -e /dev/kvm ] || [ "$ARCH" = arm64 ] || die "/dev/kvm is missing after loading KVM. See: sudo dmesg | grep -i kvm"

# 6. libvirt: running, and this user may use it without sudo.
sudo systemctl enable --now libvirtd
sudo usermod -aG libvirt,kvm "$USER"

# 7. Vagrant (HashiCorp apt repo). Debian's own vagrant package is too old.
if ! command -v vagrant >/dev/null; then
    info "Installing Vagrant..."
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp.gpg
    echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com ${VERSION_CODENAME} main" \
        | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
    sudo apt-get update
    sudo apt-get install -y vagrant
fi

# 8. vagrant-libvirt plugin (per user, compiled once: takes a few minutes).
if ! vagrant plugin list 2>/dev/null | grep -q vagrant-libvirt; then
    info "Installing the vagrant-libvirt plugin (compiles, a few minutes)..."
    vagrant plugin install vagrant-libvirt
fi

vagrant --version
vagrant plugin list
ls -l /dev/kvm 2>/dev/null || true
echo
echo "Done. If you were just added to the 'libvirt' group, log out and back in"
echo "(or prefix commands with: sg libvirt -c \"make up\"). Then: make up"
