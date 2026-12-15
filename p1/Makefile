S = scripts

all: install

# Installs VirtualBox + Vagrant on the host (Debian/Ubuntu). Then: vagrant up
install:
	bash $(S)/install.sh

# --no-parallel: libvirt would boot both VMs at once, before the server has a token for the worker
# (VirtualBox is always sequential, so nothing changes there)
up:
	vagrant up --no-parallel

# Quick check from the host: both nodes should be Ready
status:
	vagrant ssh mben-jadS -c "sudo k3s kubectl get nodes -o wide"

clean:
	vagrant destroy -f
	rm -f .k3s-node-token

re: clean up

# libvirt (arm64 Linux VM) only: if 'make up' sits on "Waiting for domain to get an IP address"
# for 5+ min, the slow boot fell into emergency mode. This presses Enter there so it carries on.
unstick:
	-virsh -c qemu:///system send-key mben-jadS KEY_ENTER
	-virsh -c qemu:///system send-key mben-jadSW KEY_ENTER

.PHONY: all install up status clean re unstick
