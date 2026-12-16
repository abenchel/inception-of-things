# Inception-of-Things (projet 1337 / 42)

Projet école : K3s + Vagrant. Seule la **Partie 2** existe (`p2/`) : 1 VM K3s server, 3 applis, Ingress Traefik.
Réponds en français. Doc d'apprentissage complète dans `docs/` (lire `docs/README.md` d'abord).

## Structure
- `p1/Vagrantfile` : idem, libvirt si `/dev/kvm` (server 1,5 Go, worker 1 Go). p1 et p2 partagent l IP .110 : une partie à la fois.
- `p2/Vagrantfile` : VM `abenchelS`, IP `192.168.56.110`. Provider auto : libvirt si `/dev/kvm` (box Fedora 45 officielle, 2 CPU / 2 Go), sinon VirtualBox (box Ubuntu, 1 CPU / 1 Go). `HOST_ARCH=amd64|arm64` force l arch.
- `p2/scripts/install.sh` (`make install`) : KVM + libvirt + Vagrant + vagrant-libvirt dans la Debian, bloque les modules VirtualBox.
- `docs/host-vm/start-debian.sh` : sur le PC, lance la Debian avec QEMU/KVM (port SSH 2222).
- `p2/scripts/server.sh` : installe K3s (`--node-ip=192.168.56.110`), applique `p2/confs/*.yaml`, puis attend Traefik + les applis (timeout 5 min).
- `p2/confs/` : app1 (1 replica), app2 (3 replicas), app3 (1), `ingress.yaml` (app1.com, app2.com, défaut -> app3).

## Règles importantes
- **Ne pas casser amd64** : c'est la config d'origine, testée et attendue en défense. Les ajouts arm64 sont conditionnels.
- Les YAML gardent `paulbouwer/hello-kubernetes:1.10` (amd64 seulement). Sur arm64, `server.sh` remplace à la volée par `1.11` (multi-arch). Ne pas modifier les YAML pour ça.
- `vagrant` se lance **dans `p2/`**.

## Environnements
| Où | Provider | Box | État |
| :--- | :--- | :--- | :--- |
| PC école amd64, Debian sous **QEMU/KVM** (SSH `-p 2222 ayoub@127.0.0.1`) | libvirt + KVM imbriqué | Fedora 45 libvirt officielle | **marche, vérifié 2026-12-15** (`make test` OK) |
| PC école amd64, Debian sous VirtualBox | VirtualBox ou KVM | — | **ne marche pas** : K3s trop lent / Guru Meditation VirtualBox |
| MacBook M3 | VirtualBox 7.2 | `bento/ubuntu-22.04` arm64 | **marche, vérifié** |
| VM Debian 13 arm64 `ttt` sur le Mac (SSH `-p 2222 abenchel@127.0.0.1`, par clé) | libvirt (émulation QEMU, pas de /dev/kvm) | `cloud-image-ubuntu-22.04-arm64` ajoutée à la main | boote, applis OK, mais Traefik timeout (trop lent) |

Dans `ttt`, `sudo` demande le mot de passe de l'utilisateur : ne jamais le saisir, demander à l'utilisateur de lancer la commande.

## Tester
```bash
cd p2 && vagrant up
curl -H "Host: app1.com" 192.168.56.110   # Hello from app1.
curl -H "Host: app2.com" 192.168.56.110   # pod change (3 replicas)
curl 192.168.56.110                       # app3
vagrant ssh -c "kubectl get pods -A"      # kubectl n'existe que dans la VM
```

## Pièges connus
- `Connection refused` juste après `vagrant up` : Traefik s'installe ~2 min après K3s (désormais attendu dans `server.sh`).
- Mac en veille -> VirtualBox met les VM en pause. Debian : cibles sleep masquées.
- DNS de `ttt` figé sur celui du wifi de l'école (10.23.1.253) : casse en partage de connexion.
- vagrant-libvirt 0.12.2 : `vagrant reload` après changement CPU/RAM plante -> utiliser `virsh setmem/setvcpus --config`.
- Détails et commandes : `docs/04-commandes-debug.md` (section 4.5), `README.md` (section 5 arm64).
