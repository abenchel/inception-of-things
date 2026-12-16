#!/bin/bash
# Runs on the HOST PC (not in the Debian VM): starts the Debian VM with QEMU/KVM instead of VirtualBox.
# No sudo needed if your user can open /dev/kvm (test: [ -w /dev/kvm ] && echo ok).
#
#   ./start-debian.sh            window (GTK)
#   ./start-debian.sh headless   no window, runs in the background
#   ssh -p 2222 <user>@127.0.0.1
#   Stop it from inside the VM:  sudo poweroff
#
# First time on a PC, convert the VirtualBox disk (VM powered off; the .vdi stays untouched):
#   mkdir -p ~/goinfre/debian-kvm && cd ~/goinfre/debian-kvm
#   qemu-img convert -p -O qcow2 ~/goinfre/<vm>/<vm>.vdi debian.qcow2
#
# Settings (environment variables):
#   VM_DISK, VM_MEM (MiB), VM_CPUS, VM_SSH_PORT
#   VM_FIRMWARE=bios|efi   must match the VirtualBox VM ("Firmware" / VBoxManage showvminfo: firmware=)
set -euo pipefail

VM_DIR=${VM_DIR:-$HOME/goinfre/debian-kvm}
VM_DISK=${VM_DISK:-$VM_DIR/debian.qcow2}
VM_MEM=${VM_MEM:-3584}           # Debian ~0.5 GB + K3s VM 2 GB + margin
VM_CPUS=${VM_CPUS:-4}
VM_SSH_PORT=${VM_SSH_PORT:-2222}
VM_FIRMWARE=${VM_FIRMWARE:-bios}

[ -f "$VM_DISK" ] || { echo "Disk not found: $VM_DISK (see the conversion steps at the top)"; exit 1; }
[ -w /dev/kvm ] || { echo "No access to /dev/kvm: KVM is needed (nested virtualization)."; exit 1; }

FIRMWARE_OPT=()
if [ "$VM_FIRMWARE" = efi ]; then
  VM_VARS=${VM_VARS:-$VM_DIR/vars.fd}
  [ -f "$VM_VARS" ] || cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VM_VARS"
  FIRMWARE_OPT=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd
                -drive if=pflash,format=raw,file="$VM_VARS")
fi

DISPLAY_OPT=(-display gtk)
[ "${1:-}" = headless ] && DISPLAY_OPT=(-display none -daemonize)

# -cpu host passes VT-x to Debian, so KVM works inside it (nested) for the K3s VMs.
# -machine pc + an e1000 card in PCI slot 3: same hardware layout as VirtualBox, so Debian
# keeps naming its network card enp0s3 and the network config written by the installer still works.
exec qemu-system-x86_64 \
  -name debian-iot \
  -enable-kvm -machine pc -cpu host \
  -smp "$VM_CPUS" -m "$VM_MEM" \
  "${FIRMWARE_OPT[@]}" \
  -drive file="$VM_DISK",if=virtio,format=qcow2,cache=none,aio=threads \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:"$VM_SSH_PORT"-:22 \
  -device e1000,netdev=n0,addr=0x3 \
  -vga std \
  "${DISPLAY_OPT[@]}"
