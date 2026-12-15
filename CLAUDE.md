# Inception-of-Things (projet 1337 / 42)

Projet école : K3s + Vagrant. Seule la **Partie 2** existe (`p2/`) : 1 VM K3s server, 3 applis, Ingress Traefik.
Réponds en français. Doc d'apprentissage complète dans `docs/` (lire `docs/README.md` d'abord).

## Structure
- `p2/Vagrantfile` : VM `abenchelS`, IP `192.168.56.110`, 1 CPU / 1 Go. Choisit la box selon `uname -m` (forçable via `HOST_ARCH=amd64|arm64`).
- `p2/scripts/server.sh` : installe K3s (`--node-ip=192.168.56.110`), applique `p2/confs/*.yaml`, puis attend Traefik + les applis (timeout 5 min).
- `p2/confs/` : app1 (1 replica), app2 (3 replicas), app3 (1), `ingress.yaml` (app1.com, app2.com, défaut -> app3).

## Règles importantes
- **Ne pas casser amd64** : c'est la config d'origine, testée et attendue en défense. Les ajouts arm64 sont conditionnels.
- Les YAML gardent `paulbouwer/hello-kubernetes:1.10` (amd64 seulement). Sur arm64, `server.sh` remplace à la volée par `1.11` (multi-arch). Ne pas modifier les YAML pour ça.
- `vagrant` se lance **dans `p2/`**.

## Environnements
| Où | Provider | Box | État |
| :--- | :--- | :--- | :--- |
| PC école amd64 | VirtualBox | `ubuntu-jammy-amd64` (cloud-images) | marche (origine) |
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
