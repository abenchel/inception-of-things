# Inception-of-Things (IoT)

- **Partie 1** (`p1/`) : deux VM Vagrant, `mben-jadS` (K3s server, `192.168.56.110`) et `mben-jadSW` (K3s agent, `192.168.56.111`).
- **Partie 2** (`p2/`) : une VM `abenchelS` (`192.168.56.110`), K3s server, trois applications web et un Ingress Traefik qui route selon l'en-tête `Host` :

| Requête | Réponse |
| :--- | :--- |
| `curl -H "Host: app1.com" 192.168.56.110` | app1 (1 replica) |
| `curl -H "Host: app2.com" 192.168.56.110` | app2 (3 replicas) |
| `curl 192.168.56.110` (tout autre Host) | app3 (par défaut) |

> Guide d'apprentissage détaillé (concepts, explication ligne par ligne, questions de soutenance, débogage) : [`docs/`](docs/README.md).

---

## 1. Architecture

Le sujet impose que **tout le projet tourne dans une machine virtuelle**. On a donc trois niveaux :

```text
PC de l'école (Ubuntu, 7,6 Go RAM)
└── QEMU/KVM ─ VM Debian 13 « incpt_f_things » (4 vCPU, 3,5 Go)   ← la « virtual machine » du sujet
    ├── p1 : Vagrant + libvirt/KVM ─ VM Fedora 45 « mben-jadS » (2 vCPU, 1,5 Go) + « mben-jadSW » (2 vCPU, 1 Go)
    │        └── K3s server + K3s agent
    └── p2 : Vagrant + libvirt/KVM ─ VM Fedora 45 « abenchelS » (2 vCPU, 2 Go)
             └── K3s (server) + Traefik + app-one / app-two ×3 / app-three
```

`start-debian.sh` lance la Debian avec **QEMU** (le programme qui crée la VM : disque, réseau, écran) accéléré par **KVM** (le noyau Linux fait exécuter la VM par le processeur). L'option `-cpu host` transmet le VT-x du PC à la Debian, ce qui lui permet de faire tourner à son tour les VM K3s avec KVM. VirtualBox n'est plus utilisé.

Le sujet autorise ce choix : *« You can use any tools you want to set up your host virtual machine as well as the provider used in Vagrant. »*

---

## 2. Utilisation au quotidien

À faire **une seule fois** : convertir le disque de la Debian (section 3.1), puis `make install` dans la Debian (section 3.2).

Ensuite, à chaque fois :

```bash
# 1. Sur le PC : démarrer la Debian (copie du script dans ~/goinfre/debian-kvm/)
~/goinfre/debian-kvm/start-debian.sh            # avec fenêtre
~/goinfre/debian-kvm/start-debian.sh headless   # ou sans fenêtre

# 2. Environ 20 s plus tard : se connecter
ssh -p 2222 ayoub@127.0.0.1

# 3. Dans la Debian : une partie à la fois
cd ~/Desktop/inception-of-things/p1   # Partie 1
make up        # 2 VM, environ 10 min — jamais avec sudo
make status    # les 2 nœuds Ready
make clean     # OBLIGATOIRE avant p2 : même IP .110, et pas assez de RAM pour les deux

cd ../p2                               # Partie 2
make up        # environ 5 à 10 min
make status    # kubectl get all,ingress dans la VM
make test      # les 3 curl du tableau ci-dessus
make clean

# 4. Éteindre la Debian
sudo poweroff
```

Dans les VM K3s : `vagrant ssh mben-jadS` (p1) ou `vagrant ssh abenchelS` (p2), puis `kubectl get nodes -o wide`, `kubectl get all`, `kubectl get ingress`.

> **`goinfre` :** le disque de la Debian (`~/goinfre/debian-kvm/debian.qcow2`, 22 Go) est sur le stockage local du poste. Il peut être absent sur un autre PC ou vidé selon les règles du campus : pousser le code sur GitHub et garder une copie du `.qcow2` ailleurs.

---

## 3. Installation de zéro

### 3.1 Sur le PC : la VM Debian sous QEMU/KVM

Prérequis : `qemu-system-x86_64`, `qemu-img`, le firmware OVMF, et l'accès à `/dev/kvm` (`[ -w /dev/kvm ] && echo ok`).

Si la Debian existe déjà dans VirtualBox, on convertit son disque (le `.vdi` n'est pas modifié) :

```bash
mkdir -p ~/goinfre/debian-kvm && cd ~/goinfre/debian-kvm
qemu-img convert -p -O qcow2 ~/goinfre/incpt_f_things/incpt_f_things.vdi debian.qcow2
cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd
```

Copier le script sur le PC (il est dans le dépôt, donc dans la Debian) et le lancer :

```bash
scp -P 2222 ayoub@127.0.0.1:Desktop/inception-of-things/docs/host-vm/start-debian.sh ~/goinfre/debian-kvm/
chmod +x ~/goinfre/debian-kvm/start-debian.sh
~/goinfre/debian-kvm/start-debian.sh
```

(La toute première fois, la Debian est encore dans VirtualBox : récupérer le script depuis GitHub, ou le recopier à la main.)

Réglages par variables : `VM_MEM` (Mio, défaut 3584), `VM_CPUS` (défaut 4), `VM_DISK`, `VM_SSH_PORT` (défaut 2222). Exemple : `VM_MEM=4096 ~/goinfre/debian-kvm/start-debian.sh`.

**Nouvelle VM créée avec virt-manager** au lieu du script : dans les détails de la VM, section **CPUs**, cocher « Copier la configuration du CPU de l'hôte (host-passthrough) ». Vérifications : sur le PC `cat /sys/module/kvm_intel/parameters/nested` → `Y` ; dans la VM `grep -c vmx /proc/cpuinfo` → plus de 0.

Pour garder de la RAM au PC, la Debian démarre en mode texte : `sudo systemctl set-default multi-user.target` (retour au bureau : `graphical.target`).

### 3.2 Dans la Debian : `make install`

`make install`, dans `p1/` ou `p2/`, lance [`p2/scripts/install.sh`](p2/scripts/install.sh) (en utilisateur normal, il appelle `sudo` lui-même) :

1. vérifie VT-x (`vmx`/`svm`), la RAM et les CPU ;
2. décharge et bloque les modules VirtualBox, qui empêchent KVM de démarrer ;
3. installe QEMU, libvirt, `dnsmasq`, `rsync` et les outils de compilation du plugin ;
4. charge KVM et vérifie `/dev/kvm` ;
5. active `libvirtd` et ajoute l'utilisateur aux groupes `libvirt` et `kvm` ;
6. installe Vagrant depuis le dépôt HashiCorp, puis le plugin `vagrant-libvirt`.

Il peut être relancé sans risque. Après l'ajout au groupe `libvirt`, se déconnecter et se reconnecter (ou `sg libvirt -c "make up"`).

---

## 4. Ce qui a changé, et pourquoi

### 4.1 Avant / après

| | Avant | Maintenant |
| :--- | :--- | :--- |
| VM Debian (PC) | VirtualBox 7.2, 4,8 Go, 4 vCPU, bureau GNOME | **QEMU/KVM**, 3,5 Go, 4 vCPU, mode texte |
| Provider Vagrant (Debian) | VirtualBox | **libvirt/KVM** (choisi automatiquement si `/dev/kvm` existe) |
| Box | `ubuntu-jammy-amd64` (Ubuntu 22.04, cloud-images.ubuntu.com) | **Fedora 45 Cloud, box libvirt officielle** (download.fedoraproject.org) ; la box Ubuntu reste pour VirtualBox |
| Ressources VM K3s | 1 vCPU, 1 Go | p2 : **2 vCPU, 2 Go** ; p1 : server **2 vCPU, 1,5 Go**, worker **2 vCPU, 1 Go** (`CPUS=`, `MEMORY=`) ; inchangé sous VirtualBox |
| `server.sh` | Ubuntu seulement (`apt`) | Ubuntu (`apt`) **et** Fedora (`dnf`, correctifs réseau, firewalld coupé), `--flannel-iface` explicite, relançable |
| `make install` (p1 et p2) | `p1/scripts/install.sh` (VirtualBox) | **`p2/scripts/install.sh`** (KVM + libvirt) |
| `p1/Vagrantfile` | VirtualBox sur amd64, libvirt seulement sur arm64 | libvirt dès que `/dev/kvm` existe, box Fedora 45 libvirt x86_64 officielle |
| Applications, Ingress, IP, nom de VM | — | **inchangés** (`confs/*.yaml` non modifiés) |

### 4.2 Les problèmes rencontrés, dans l'ordre

1. **`make up` lancé avec `sudo`** : le dossier `.vagrant` appartenait à root et la VM n'était jamais créée. → Toujours lancer `make up` en utilisateur normal ; si besoin `sudo chown -R $USER: .vagrant`.
2. **Le PC entier se figeait** : la Debian avait 4,8 Go sur 7,6 Go, plus VS Code. → Debian réduite à 3,5 Go et passée en mode texte.
3. **État Vagrant corrompu après un gel** (« VM was created with a user that doesn't match ») : fichiers de `.vagrant` vides. → `VBoxManage unregistervm abenchelS --delete` puis `rm -rf .vagrant`.
4. **VirtualBox dans VirtualBox trop lent pour K3s** : dès le démarrage de K3s, l'horloge de la VM prenait 60 s de retard et son SSH ne répondait plus, avec 1, 2 ou 8 vCPU. → Passage à libvirt/KVM dans la Debian.
5. **KVM dans une Debian sous VirtualBox : plantage de VirtualBox** (`Guru Meditation -2701 VERR_VMM_RING0_ASSERTION`, `pgmPoolTracDerefGCPhys … fIsNested=true`), un bug de la pagination imbriquée de VirtualBox 7.2.22. → La Debian tourne désormais sous QEMU/KVM : KVM dans KVM est la combinaison imbriquée la mieux supportée.
6. **VM K3s à 1 Go : nœud `NotReady`** (168 Mo libres, API « TLS handshake timeout »). Fedora 45 + K3s 1.37 ne tient pas dans 1 Go. → 2 Go et 2 vCPU sous libvirt.
7. **VirtualBox et KVM ne peuvent pas partager VT-x** dans le même noyau, même sans VM allumée. → `install.sh` bloque les modules VirtualBox dans la Debian.

### 4.3 Conformité au sujet

- **Tout tourne dans une VM** (la Debian) : oui.
- **Provider Vagrant libre** : explicitement autorisé (page 4).
- **`box_url` publiée par la distribution elle-même** : la box libvirt vient de `download.fedoraproject.org` (Fedora), la box VirtualBox de `cloud-images.ubuntu.com` (Ubuntu).
- **Dernière version stable de la distribution** : Fedora 45 sous libvirt. La branche VirtualBox utilise encore Ubuntu 22.04, qui n'est pas la dernière LTS.
- **1 CPU et 512 Mo/1 Go** : le sujet le *conseille fortement* sans l'imposer. Sous libvirt la VM a 2 vCPU / 2 Go, nécessaires en virtualisation imbriquée (point 6 ci-dessus) : à justifier en soutenance.
- **Partie 1** : 2 machines Vagrant, noms login + `S` / login + `SW`, IP `.110` / `.111` sur une interface dédiée, SSH sans mot de passe, K3s controller + agent, `kubectl` : vérifié (`make status`, les 2 nœuds `Ready`).
- **Partie 2** : nom `abenchelS`, IP `192.168.56.110`, 3 replicas pour app2, Ingress : inchangés, vérifié (`make test`).

---

## 5. Fichiers

```text
p2/
├── Makefile            install / up / status / test / clean / re
├── Vagrantfile         VM abenchelS ; provider et box choisis automatiquement
├── scripts/
│   ├── install.sh      installe KVM, libvirt, Vagrant, vagrant-libvirt (dans la Debian)
│   └── server.sh       dans la VM : réseau, K3s, applications, attente de Traefik
└── confs/
    ├── app1.yaml       Deployment + Service app-one (1 replica)
    ├── app2.yaml       Deployment + Service app-two (3 replicas)
    ├── app3.yaml       Deployment + Service app-three (1 replica)
    └── ingress.yaml    app1.com -> app-one, app2.com -> app-two, défaut -> app-three
p1/
├── Makefile            install / up / status / clean / re
├── Vagrantfile         mben-jadS + mben-jadSW ; provider et box choisis automatiquement
├── scripts/            base.sh, k3s-server.sh, k3s-worker.sh, fetch-token.sh (jeton du server)
└── conf/               00-vagrant-hardening.conf (SSH)
docs/host-vm/
└── start-debian.sh     sur le PC : lance la Debian avec QEMU/KVM
```

Choix du provider dans le `Vagrantfile` :

| Hôte (là où tourne Vagrant) | Provider | Box |
| :--- | :--- | :--- |
| Linux avec `/dev/kvm` (la Debian) | libvirt + KVM | Fedora 45 libvirt x86_64 (officielle) |
| Linux arm64 sans KVM (Debian arm64 sur Mac) | libvirt, émulation QEMU | Fedora 45 libvirt aarch64 (officielle) — **non testé** |
| Autre (macOS, Linux sans KVM) | VirtualBox | Ubuntu 22.04 officielle (amd64) / `bento/ubuntu-22.04` (arm64) |

Forcer un provider : `VAGRANT_DEFAULT_PROVIDER=virtualbox make up` (ou `libvirt`).

---

## 6. Dépannage

| Symptôme | Cause / solution |
| :--- | :--- |
| `Permission denied` / `.vagrant` appartient à root | `make up` lancé avec `sudo` : `sudo chown -R $USER: .vagrant` |
| `kvm: enabling virtualization failed`, pas de `/dev/kvm` | Modules VirtualBox chargés : `make install` (ou `sudo modprobe -r vboxnetadp vboxnetflt vboxdrv && sudo modprobe kvm_intel`) |
| `Call to virConnectOpen failed: permission denied` | Pas encore dans le groupe `libvirt` : se reconnecter ou `sg libvirt -c "make up"` |
| Nœud `NotReady`, `TLS handshake timeout` | VM K3s trop petite : garder `MEMORY=2048`, `CPUS=2` |
| `Connection refused` sur `192.168.56.110` juste après le démarrage | Traefik démarre environ 1 min après K3s ; `server.sh` l'attend déjà |
| Guru Meditation VirtualBox | Ne plus lancer la Debian dans VirtualBox : `docs/host-vm/start-debian.sh` |
| `/vagrant` pas à jour après modification de `confs/` | Sous libvirt c'est une copie rsync : `vagrant rsync` puis `vagrant provision` |
| PC figé | Pas assez de RAM : fermer navigateur et VS Code inutiles, Debian en mode texte |
| `make up` p1 ou p2 échoue, IP `192.168.56.110` déjà prise | L'autre partie tourne encore : `make clean` dans son dossier |
| Debian introuvable après changement de poste | `goinfre` est local au poste : restaurer la copie du `.qcow2` |

Plus de commandes : [`docs/04-commandes-debug.md`](docs/04-commandes-debug.md).

---

## 7. Dépôt

```text
.
├── p1/      Partie 1 (K3s server + worker)
├── p2/      Partie 2 (K3s + 3 applications + Ingress)
├── p3/      Partie 3 (K3d + Argo CD)
├── bonus/   GitLab local
└── docs/    guide d'apprentissage + docs/host-vm/start-debian.sh
```
