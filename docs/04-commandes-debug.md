# 4. Commandes et dépannage

## 4.1 Vagrant (sur ta machine, dans `p1/` ou `p2/`)

| Commande | Effet |
| :--- | :--- |
| `vagrant up` | Crée, démarre et provisionne |
| `vagrant status` | État des VM |
| `vagrant ssh [nom]` | Entrer dans la VM |
| `vagrant provision` | Relancer le script sans recréer la VM |
| `vagrant reload --provision` | Redémarrer + relancer le script |
| `vagrant halt` | Éteindre |
| `vagrant destroy -f` | Supprimer (repartir de zéro) |
| `vagrant box list` | Boxes en cache |
| `vagrant global-status --prune` | Toutes les VM Vagrant de la machine, où qu'elles soient |
| `HOST_ARCH=amd64 vagrant up` | Forcer la branche amd64 du Vagrantfile |

> `vagrant up` doit être lancé **dans le dossier qui contient le Vagrantfile**. Sinon : "A Vagrant environment or target machine is required".

## 4.2 kubectl (dans la VM, ou là où est le kubeconfig)

### Regarder
```bash
kubectl get nodes -o wide          # nœuds, IP, version
kubectl get all                    # pods, services, deployments du namespace courant
kubectl get pods -A                # pods de TOUS les namespaces
kubectl get pods -o wide           # + IP du pod et nœud où il tourne
kubectl get pods -w                # suivre en direct (Ctrl+C pour sortir)
kubectl get ingress
kubectl get endpoints app-two      # les IP de pods derrière un Service
kubectl get deploy app-one -o yaml # l'objet complet tel que vu par le cluster
```

### Comprendre
```bash
kubectl describe pod <pod>         # LA commande de debug : regarde la section "Events" en bas
kubectl logs <pod>                 # sortie de l'appli
kubectl logs -f deploy/app-two     # suivre les logs d'un des pods du deployment
kubectl logs <pod> --previous      # logs du conteneur précédent (après un crash)
kubectl get events --sort-by=.lastTimestamp
```

### Agir
```bash
kubectl apply -f fichier.yaml      # créer / mettre à jour (idempotent)
kubectl delete -f fichier.yaml     # supprimer ce que décrit le fichier
kubectl delete pod <pod>           # le Deployment en recrée un
kubectl scale deploy app-one --replicas=3
kubectl rollout restart deploy app-two   # redémarrer proprement les pods
kubectl rollout status deploy app-two
kubectl rollout undo deploy app-two      # revenir à la version précédente
kubectl exec -it <pod> -- sh       # shell dans le conteneur
kubectl port-forward svc/app-one 8080:80 # accéder à un Service depuis localhost:8080
```

### Namespaces
```bash
kubectl get pods -n kube-system    # Traefik, CoreDNS, ServiceLB...
kubectl config set-context --current --namespace=dev   # changer le namespace par défaut
```

## 4.3 Spécifique K3s (dans la VM)

```bash
sudo systemctl status k3s          # server (k3s-agent sur un worker)
sudo journalctl -u k3s -f          # logs de K3s
sudo crictl ps                     # conteneurs vus par containerd
sudo crictl images                 # images téléchargées
cat /var/lib/rancher/k3s/server/node-token   # token pour joindre un agent (P1)
/usr/local/bin/k3s-uninstall.sh    # désinstaller K3s (agent : k3s-agent-uninstall.sh)
```

## 4.4 Méthode de dépannage

Toujours du bas vers le haut : **nœud → pod → service → ingress → réseau**.

```text
curl ne répond pas ?
 1. kubectl get nodes            -> Ready ?          sinon : journalctl -u k3s
 2. kubectl get pods             -> Running 1/1 ?    sinon : kubectl describe pod (Events)
 3. kubectl get endpoints <svc>  -> des IP ?         sinon : labels/selector ne matchent pas
 4. kubectl get ingress          -> règles OK ?      sinon : host / nom de service / port
 5. curl depuis la VM : curl -H "Host: app1.com" localhost
                                 -> marche ?         alors problème réseau VM <-> ta machine
```

### États de pod fréquents

| État | Cause probable | Que faire |
| :--- | :--- | :--- |
| `Pending` | Pas assez de RAM/CPU, ou pas de nœud disponible | `kubectl describe pod`, augmenter `vb.memory` |
| `ContainerCreating` (long) | Téléchargement de l'image en cours | Attendre, vérifier Internet dans la VM |
| `ImagePullBackOff` / `ErrImagePull` | Nom/tag d'image faux, ou **pas de version pour ton architecture** | `describe` : si "no matching manifest for linux/arm64", changer d'image (voir chapitre 1.2) |
| `CrashLoopBackOff` | L'appli démarre puis plante | `kubectl logs <pod> --previous` |
| `Running` mais `0/1` | La sonde de santé (readiness) échoue | `describe`, vérifier le port |

### Erreurs HTTP

| Symptôme | Cause probable |
| :--- | :--- |
| `404 page not found` (texte brut) | Traefik répond mais aucune règle Ingress ne correspond (mauvais `Host`, Ingress pas appliqué) |
| `Bad Gateway` / `Service Unavailable` | Règle trouvée mais le Service n'a pas de pod prêt (endpoints vides, mauvais `targetPort`) |
| `Connection refused` | Traefik/ServiceLB pas encore démarré : `kubectl get pods -n kube-system` |
| Timeout | Réseau : la VM a-t-elle bien l'IP ? `vagrant ssh -c "ip -br a"` |

### Erreurs Vagrant / VirtualBox
Voir la section "Quick Troubleshooting" du [README principal](../README.md#8-quick-troubleshooting).

## 4.5 Les commandes réellement utilisées pendant la mise en place

Journal des commandes qui ont servi à faire marcher et à vérifier la Partie 2 (Mac M3 et VM Debian arm64).

### Tester les applis depuis le Mac (dans `p2/`)

```bash
curl -H "Host: app1.com" 192.168.56.110      # -> "Hello from app1."
curl -H "Host: app2.com" 192.168.56.110      # relancer 6 fois : le nom du pod change (3 replicas)
curl 192.168.56.110                          # pas de Host -> app3 (règle par défaut)
curl -H "Host: inconnu.com" 192.168.56.110   # host inconnu -> app3 aussi
```

> Piège rencontré : en zsh, `${h:+-H "Host: $h"}` ne se découpe pas en deux mots, le header part mal formé et tout tombe sur app3. Écrire `-H "Host: app1.com"` en clair.

### Regarder le cluster sans entrer dans la VM

`kubectl` n'existe que **dans** la VM (sur le Mac : "command not found"). On passe donc par `vagrant ssh -c` :

```bash
vagrant ssh -c "kubectl get pods -A"                 # tous les pods
vagrant ssh -c "kubectl get ingress"
vagrant ssh -c "kubectl get pods -n kube-system -w"  # suivre l'install de Traefik en direct (Ctrl+C)
vagrant ssh -c "kubectl get svc -n kube-system traefik"   # EXTERNAL-IP doit être 192.168.56.110
vagrant ssh -c "ip -br a"                            # interfaces : eth0 NAT, eth1 192.168.56.110, cni0...
```

Tester une appli **sans Traefik** (isole le problème : appli ou ingress ?) :

```bash
vagrant ssh -c "kubectl get svc"                     # ClusterIP de app-one, ex. 10.43.12.114
vagrant ssh -c "curl -s 10.43.12.114"                # répond -> l'appli marche, le souci est Traefik
```

### VM Debian arm64 (VirtualBox) + libvirt dedans

```bash
# Accès SSH par clé (sur le Mac, une seule fois)
ssh-copy-id -p 2222 abenchel@127.0.0.1

# Empêcher Debian de se mettre en veille (VirtualBox met alors la VM en pause)
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target

# Box arm64 libvirt ajoutée à la main (le Vagrant de Debian ignore l'architecture)
curl -fL -o arm64.box https://vagrantcloud.com/cloud-image/boxes/ubuntu-22.04/versions/20260926.0.0/providers/libvirt/arm64/vagrant.box
vagrant box add --name cloud-image-ubuntu-22.04-arm64 arm64.box && rm arm64.box
vagrant up --provider=libvirt

# "Volume for domain is already created" : supprimer le disque orphelin
vagrant destroy -f
virsh -c qemu:///system vol-delete abenchelS.img default

# Passer la VM K3s à 2 CPU / 2 Go (vagrant reload plante : bug vagrant-libvirt 0.12.2)
export LIBVIRT_DEFAULT_URI=qemu:///system
virsh setmem abenchelS 2097152 --config
virsh setvcpus abenchelS 2 --config --maximum
virsh setvcpus abenchelS 2 --config

# D'où vient 192.168.121.15 (IP de gestion donnée par le DHCP de libvirt)
virsh -c qemu:///system net-dhcp-leases vagrant-libvirt
```

> `virsh` se lance dans **Debian** (l'hôte libvirt), pas dans la VM K3s : `vagrant ssh -c "virsh ..."` donne "command not found".

### Côté Mac : VirtualBox

```bash
VBoxManage list runningvms
VBoxManage controlvm ttt resume          # VM en pause (Mac en veille)
VBoxManage controlvm ttt reset           # VM figée : redémarrage brutal
VBoxManage startvm ttt --type headless   # démarrer sans fenêtre
caffeinate -dims                         # empêcher le Mac de dormir tant que la commande tourne
# DNS de la VM qui suit celui du Mac (wifi école / partage de connexion), VM éteinte :
VBoxManage modifyvm ttt --natdnshostresolver1 on
```

### Ce qu'on en retient

| Symptôme vu | Vraie cause | Commande qui l'a montré |
| :--- | :--- | :--- |
| `curl` : Connection refused juste après `vagrant up` | Traefik pas encore installé (~2 min) | `kubectl get pods -n kube-system -w` |
| Pods bloqués `ContainerCreating`, "lookup registry-1.docker.io" | DNS de Debian périmé (changement de réseau) | `kubectl describe pod` (Events) |
| `helm-install-traefik-crd` en Error en boucle (Debian) | VM émulée trop lente, l'API timeout | `kubectl logs` du job, `uptime` (charge ~11) |
| SSH coupé, VM figée | Mac ou Debian en veille | logs VirtualBox, `VBoxManage list runningvms` |

---

**Suite :** [5. Utiliser tout ça en entreprise](05-en-entreprise.md)
