#!/bin/bash
# Runs on the HOST (make install): installs VirtualBox and Vagrant on Debian/Ubuntu.
# Run as a normal user with sudo. Safe to run again: installed parts are skipped.
set -euo pipefail

VBOX_PKG=virtualbox-7.2
. /etc/os-release
CODENAME="$VERSION_CODENAME"
ARCH=$(dpkg --print-architecture)

die() { echo "ERROR: $*" >&2; exit 1; }

case "${ID:-}${ID_LIKE:-}" in
    *debian*|*ubuntu*) ;;
    *) die "this script supports Debian/Ubuntu only (found: ${PRETTY_NAME:-unknown})." ;;
esac
[ "$ARCH" = amd64 ] || die "VirtualBox packages are amd64 only (found: $ARCH)."

# 1. Hardware virtualization. VirtualBox 7 cannot start a VM without VT-x/AMD-V.
#    Inside a VM, this flag only shows up if the outer hypervisor exposes it
#    (VirtualBox: Settings > System > Processor > "Enable Nested VT-x/AMD-V",
#     VMware: "Virtualize Intel VT-x/EPT", Hyper-V: Set-VMProcessor -ExposeVirtualizationExtensions $true).
if ! grep -qE '\b(vmx|svm)\b' /proc/cpuinfo; then
    die "no VT-x/AMD-V in this machine's CPU flags. If this is a VM, enable nested virtualization on the outer hypervisor, then reboot this VM."
fi

# 2. Resources: the two guests take 3 GiB RAM and 3 vCPUs in total.
MEM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
[ "$MEM_MB" -ge 4500 ] || echo "WARNING: only ${MEM_MB} MiB RAM. The guests need 3 GiB; give this machine at least 5 GiB."
[ "$(nproc)" -ge 2 ] || echo "WARNING: only $(nproc) CPU. Give this machine at least 2 (better 4)."

sudo apt-get update
sudo apt-get install -y ca-certificates curl gpg make
sudo install -m 0755 -d /etc/apt/keyrings

# 3. VirtualBox (Oracle apt repo, virtualbox.org/wiki/Linux_Downloads).
#    Kernel headers are needed to build the vboxdrv module for the running kernel.
if ! command -v VBoxManage >/dev/null; then
    sudo curl -fsSL https://www.virtualbox.org/download/oracle_vbox_2016.asc -o /etc/apt/keyrings/oracle-virtualbox.asc
    echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/oracle-virtualbox.asc] https://download.virtualbox.org/virtualbox/debian $CODENAME contrib" \
        | sudo tee /etc/apt/sources.list.d/virtualbox.list >/dev/null
    sudo apt-get update
    sudo apt-get install -y "linux-headers-$(uname -r)" dkms "$VBOX_PKG"
fi

# 4. KVM and VirtualBox cannot both use VT-x. Since Linux 6.12, kvm takes it as
#    soon as the module loads, and VirtualBox then fails (VERR_VMX_IN_VMX_ROOT_MODE).
#    libvirt is not used here, so unload kvm and keep it from loading at boot.
if lsmod | grep -q '^kvm'; then
    echo "Unloading KVM (it blocks VirtualBox)..."
    sudo modprobe -r kvm_intel kvm_amd kvm 2>/dev/null \
        || die "could not unload kvm (a libvirt/QEMU VM is probably running). Stop it, or reboot after this script."
fi
printf 'blacklist kvm_intel\nblacklist kvm_amd\n' | sudo tee /etc/modprobe.d/blacklist-kvm-for-virtualbox.conf >/dev/null

# 5. Make sure the VirtualBox kernel module is built and loaded.
if ! lsmod | grep -q '^vboxdrv'; then
    sudo /sbin/vboxconfig || true
fi
if ! lsmod | grep -q '^vboxdrv'; then
    if command -v mokutil >/dev/null && mokutil --sb-state 2>/dev/null | grep -qi enabled; then
        die "Secure Boot is on and blocks the unsigned vboxdrv module. Turn Secure Boot off in this machine's firmware settings."
    fi
    die "vboxdrv is not loaded. See: sudo /sbin/vboxconfig"
fi

# 6. Vagrant (HashiCorp apt repo, developer.hashicorp.com/vagrant/install)
if ! command -v vagrant >/dev/null; then
    curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp.gpg
    echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $CODENAME main" \
        | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
    sudo apt-get update
    sudo apt-get install -y vagrant
fi

# 7. A vagrant-libvirt plugin would compete with VirtualBox; the Vagrantfile
#    forces VirtualBox anyway, this is only a heads-up.
if vagrant plugin list 2>/dev/null | grep -q vagrant-libvirt; then
    echo "NOTE: vagrant-libvirt plugin found. It is not used (the Vagrantfile forces VirtualBox)."
fi

VBoxManage --version
vagrant --version
echo "Done. Next: vagrant up"
