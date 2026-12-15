#!/bin/bash
# Runs on the HOST PC (not in the Debian VM): starts the Debian VM with QEMU/KVM.
# No sudo needed if your user can open /dev/kvm (test: [ -w /dev/kvm ] && echo ok).
#
#   ./start-debian.sh            window (GTK)
#   ./start-debian.sh headless   no window, runs in the background
#   ssh -p 2222 ayoub@127.0.0.1  then work in ~/Desktop/inception-of-things
#   Stop it from inside the VM:  sudo poweroff
#
# First time only, convert the VirtualBox disk (the .vdi stays untouched):
#   mkdir -p ~/goinfre/debian-kvm && cd ~/goinfre/debian-kvm
#   qemu-img convert -p -O qcow2 ~/goinfre/incpt_f_things/incpt_f_things.vdi debian.qcow2
#   cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd
#
# Settings (environment variables): VM_DIR, VM_DISK, VM_VARS, VM_MEM (MiB), VM_CPUS, VM_SSH_PORT
set -euo pipefail

VM_DIR=${VM_DIR:-$HOME/goinfre/debian-kvm}
VM_DISK=${VM_DISK:-$VM_DIR/debian.qcow2}
VM_VARS=${VM_VARS:-$VM_DIR/vars.fd}          # UEFI variables (the Debian VM boots in EFI mode)
VM_MEM=${VM_MEM:-3584}                       # Debian ~0.5 GB + K3s VM 2 GB + margin
VM_CPUS=${VM_CPUS:-4}
VM_SSH_PORT=${VM_SSH_PORT:-2222}
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd

[ -f "$VM_DISK" ] || { echo "Disk not found: $VM_DISK (see the conversion steps at the top)"; exit 1; }
[ -f "$VM_VARS" ] || cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VM_VARS"
[ -w /dev/kvm ] || { echo "No access to /dev/kvm: KVM is needed (nested virtualization)."; exit 1; }

DISPLAY_OPT=(-display gtk)
[ "${1:-}" = headless ] && DISPLAY_OPT=(-display none -daemonize)

# -cpu host passes VT-x to Debian, so KVM works inside it (nested) for the K3s VM.
exec qemu-system-x86_64 \
  -name incpt_f_things \
  -enable-kvm -machine q35 -cpu host \
  -smp "$VM_CPUS" -m "$VM_MEM" \
  -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
  -drive if=pflash,format=raw,file="$VM_VARS" \
  -drive file="$VM_DISK",if=virtio,format=qcow2,cache=none,aio=threads \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:"$VM_SSH_PORT"-:22 \
  -device virtio-net-pci,netdev=n0 \
  -device virtio-vga \
  "${DISPLAY_OPT[@]}"
