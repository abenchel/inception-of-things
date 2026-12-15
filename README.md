# Inception-of-Things (IoT) — Setup & Reference Guide

A step-by-step guide to setting up the host virtual machine, installing **VirtualBox** and **Vagrant**, and running the **Inception-of-Things** Kubernetes (K3s / K3d / Argo CD) project.

> 📚 **Learning guide (French):** concepts, line-by-line explanation, defense questions, debugging and real-world usage in [`docs/`](docs/README.md).

---

## 1. Architecture Overview (2-Layer Setup)

Because the entire project must be run inside a virtual machine, your setup uses **nested virtualization** (a VM running inside another VM):

| Layer | Environment | Role |
| :--- | :--- | :--- |
| **Layer 1 (Host PC)** | School iMac (Ubuntu) + VirtualBox | Runs your **Debian Host VM** |
| **Layer 2 (Inside Debian VM)** | Debian + VirtualBox + Vagrant | Runs your **Part 1 & Part 2 K3s VMs** (and Docker/K3d for Part 3) |

> **Tip:** If `vagrant` is already installed on the host Ubuntu PC (`vagrant --version`), you can run Part 1 and Part 2 directly on Ubuntu and only use the Debian VM for Part 3. Otherwise, follow the full nested setup below.

---

## 2. Host Debian VM Setup (On the School Ubuntu PC)

Before installing anything inside Debian, make sure your Debian VM has enough resources and **nested virtualization** enabled.

### Recommended VM Specs
* **OS:** Debian 12 (Bookworm) — `amd64`
* **RAM:** At least **4096 MB** (4 GB)
* **CPUs:** At least **2 CPUs**
* **Disk:** At least **30 GB**

### Enable Nested Virtualization
1. **Shut down** your Debian VM completely.
2. In VirtualBox on the host PC, open **Settings → System → Processor** and check **Enable Nested VT-x/AMD-V**.
   * *Alternatively, via terminal on the host Ubuntu PC:*
     ```bash
     # Replace "Debian" with the exact name of your VM
     VBoxManage modifyvm "Debian" --nested-hw-virt on
     ```
3. Start your Debian VM, open a terminal inside it, and verify nested virtualization is active:
   ```bash
   egrep -c '(vmx|svm)' /proc/cpuinfo
   ```
   > **Expected output:** A number greater than `0` (e.g., `2` or `4`). If it prints `0`, nested virtualization is not enabled yet.

---

## 3. Install VirtualBox (Inside the Debian VM)

Debian does not include VirtualBox in its default repositories, so you need to add Oracle's official repository first.

```bash
# 1. Update packages and install prerequisites
sudo apt update
sudo apt install -y curl gpg lsb-release linux-headers-$(uname -r) build-essential dkms

# 2. Add Oracle VirtualBox GPG key and repository
curl -fsSL https://www.virtualbox.org/download/oracle_vbox_2016.asc | sudo gpg --dearmor -o /usr/share/keyrings/oracle-virtualbox-2016.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/oracle-virtualbox-2016.gpg] https://download.virtualbox.org/virtualbox/debian $(lsb_release -cs) contrib" | sudo tee /etc/apt/sources.list.d/virtualbox.list

# 3. Install VirtualBox
sudo apt update
sudo apt install -y virtualbox-7.0
```

**Verify installation:**
```bash
vboxmanage --version
```

---

## 4. Install Vagrant (Inside the Debian VM)

Add HashiCorp's official repository and install Vagrant:

```bash
# 1. Add HashiCorp GPG key and repository
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list

# 2. Install Vagrant
sudo apt update && sudo apt install -y vagrant
```

**Verify installation:**
```bash
vagrant --version
```

---

## 5. Running on a MacBook Apple Silicon (arm64: M1 / M2 / M3)

The same `p2/` folder works on **both** architectures. Nothing to edit: the architecture is detected automatically.

| | amd64 (school PC / Debian VM) | arm64 (MacBook M-series) |
| :--- | :--- | :--- |
| Detection | `uname -m` = `x86_64` | `uname -m` = `arm64` |
| Vagrant box | `ubuntu-jammy-amd64` (official Ubuntu cloud image) | `bento/ubuntu-22.04` (arm64 VirtualBox build) |
| App image | `paulbouwer/hello-kubernetes:1.10` | `paulbouwer/hello-kubernetes:1.11` (1.10 is amd64-only) |
| Where it is chosen | `p2/Vagrantfile` (top `if ARM64`) | `p2/scripts/server.sh` (`fix_image`) |

The YAML files in `confs/` are **not modified**: on arm64, `server.sh` swaps the image tag on the fly before `kubectl apply`.

### Requirements on macOS
* **VirtualBox 7.1 or newer** (first version with Apple Silicon support): `VBoxManage --version`
* **Vagrant 2.4 or newer** (picks the arm64 box automatically): `vagrant --version`
* No nested virtualization needed: the K3s VM runs directly on the Mac.

```bash
cd p2
vagrant up
curl -H "Host: app1.com" 192.168.56.110
```

### Forcing an architecture
To test the other branch, or if detection is wrong:
```bash
HOST_ARCH=amd64 vagrant up
```
```bash
HOST_ARCH=arm64 vagrant up
```

### Editing on amd64 without breaking arm64 (and vice versa)
* Changing the amd64 box: edit only the `else` branch of the `if ARM64` block in `p2/Vagrantfile`.
* Changing the app image: if the new tag is multi-arch (check on Docker Hub, "OS/ARCH" column), put it in the YAMLs and delete the `fix_image` swap in `server.sh`. If it is amd64-only, update the `sed` line so arm64 still gets a working tag.
* Anything else (IP, memory, YAMLs, ingress) is shared by both.

### Inside a Debian arm64 VM on the Mac (libvirt, nested)
Debian arm64 uses **libvirt** (`vagrant-libvirt`) instead of VirtualBox. The `if ARM64` libvirt block in `p2/Vagrantfile` handles it: box `cloud-image/ubuntu-22.04` (bento has no libvirt arm64 build), UEFI firmware, arm64 CPU, no x86-only devices, `/vagrant` copied with rsync.

```bash
sudo apt install -y vagrant vagrant-libvirt libvirt-daemon-system qemu-system-arm qemu-efi-aarch64 rsync
```
```bash
sudo usermod -aG libvirt $USER   # then log out and back in
```
Add the arm64 box once (Debian's Vagrant 2.3.x ignores box architecture and would download amd64):
```bash
curl -fL -o arm64.box https://vagrantcloud.com/cloud-image/boxes/ubuntu-22.04/versions/20260926.0.0/providers/libvirt/arm64/vagrant.box
```
```bash
vagrant box add --name cloud-image-ubuntu-22.04-arm64 arm64.box && rm arm64.box
```
```bash
cd p2 && vagrant up --provider=libvirt
```

* **Slow:** if `ls /dev/kvm` finds nothing, the VM is fully emulated in software. Boot and K3s can take 10+ minutes (`boot_timeout` is set to 900 s).
* **`/vagrant` is a copy:** after editing `confs/`, run `vagrant rsync` (or `vagrant reload --provision`).
* **NVRAM error at start** (`Unable to find any firmware` / vars file missing):
  ```bash
  sudo cp /usr/share/AAVMF/AAVMF_VARS.fd /var/lib/libvirt/qemu/nvram/abenchelS_VARS.fd
  ```
* Running directly on macOS (above) is faster and simpler; this route only mirrors the school "everything in a VM" setup.

---

## 6. Project Repository Structure

Place all project files in the required root directories:

```text
.
├── p1/                 # Part 1: K3s Server + Agent (2 VMs)
│   ├── Vagrantfile
│   ├── scripts/
│   └── confs/
├── p2/                 # Part 2: K3s Mono-server + 3 Apps + Ingress (1 VM)
│   ├── Vagrantfile
│   ├── scripts/
│   │   └── server.sh
│   └── confs/
│       ├── app1.yaml
│       ├── app2.yaml
│       ├── app3.yaml
│       └── ingress.yaml
├── p3/                 # Part 3: K3d + Argo CD (GitOps)
│   ├── scripts/
│   └── confs/
└── bonus/              # Optional: Local GitLab + Argo CD
    ├── scripts/
    └── confs/
```

---

## 7. Useful Vagrant & K3s Commands

### Managing VMs (run inside `p1/` or `p2/`)
```bash
vagrant validate        # Check Vagrantfile syntax
vagrant up              # Create, boot, and provision VM(s)
vagrant status          # Check if VM(s) are running
vagrant ssh             # Connect via SSH (add VM name in p1, e.g., vagrant ssh <login>S)
vagrant halt            # Stop VM(s) cleanly
vagrant destroy -f      # Delete VM(s) completely for a fresh start
```

### Verifying Part 2 (K3s + 3 Apps + Traefik Ingress)
Inside the VM (`vagrant ssh`):
```bash
kubectl get nodes -o wide
kubectl get all
kubectl get ingress
```

From the Debian terminal (outside the K3s VM):
```bash
# Test Host-based routing via Traefik Ingress
curl -H "Host: app1.com" 192.168.56.110   # -> App 1
curl -H "Host: app2.com" 192.168.56.110   # -> App 2 (3 replicas)
curl 192.168.56.110                       # -> App 3 (default)
```

*(Optional) To open `app1.com` and `app2.com` in a web browser inside Debian:*
```bash
echo "192.168.56.110 app1.com app2.com" | sudo tee -a /etc/hosts
```

---

## 8. Quick Troubleshooting

* **`vboxmanage: command not found`:** VirtualBox is not installed yet or failed to install. Re-run Step 3 and check that `linux-headers-$(uname -r)` installed without errors.
* **`VT-x is not available` when running `vagrant up`:** Nested virtualization is disabled on your outer Debian VM. Shut down Debian and re-check Step 2.
* **`/etc/vbox/networks.conf` IP range error (`192.168.56.x`):** VirtualBox 6.1.28+ restricts host-only IP ranges by default. Allow the range with:
  ```bash
  sudo mkdir -p /etc/vbox
  echo "* 192.168.56.0/24" | sudo tee -a /etc/vbox/networks.conf
  ```
* **`no matching manifest for linux/arm64` / pods in `ImagePullBackOff` on the Mac:** the image has no arm64 build. Check the swap in `p2/scripts/server.sh` (see Section 5).
* **Box not found for arm64 / `vagrant up` downloads an amd64 box on the Mac:** update Vagrant to 2.4+ and VirtualBox to 7.1+.
