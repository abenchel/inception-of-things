# 3. Le sujet complet : Partie 1, Partie 3, Bonus

> **Attention :** ce chapitre résume le sujet Inception-of-Things **de mémoire**. Les noms, IP et contraintes exactes peuvent différer selon la version du PDF. **Le PDF officiel de l'intra fait foi** : relis-le et corrige ce fichier si besoin.

Vue d'ensemble :

| Partie | Outil | Machines | Ce qu'on apprend |
| :--- | :--- | :--- | :--- |
| **P1** | Vagrant + K3s | 2 VM (server + worker) | Monter un cluster multi-nœuds |
| **P2** | Vagrant + K3s | 1 VM | Deployments, Services, Ingress |
| **P3** | K3d + Argo CD | Pas de Vagrant, Docker | GitOps : déployer depuis Git |
| **Bonus** | GitLab local | Dans le cluster | Remplacer GitHub par un GitLab hébergé soi-même |

Structure attendue à la racine du dépôt : `p1/`, `p2/`, `p3/`, `bonus/`.

---

## 3.1 Partie 1 : K3s et Vagrant (2 machines)

### Ce qu'il faut
* Un `Vagrantfile` avec **2 VM** :
  * `<login>S` (ex. `abenchelS`), IP `192.168.56.110` : K3s en mode **server** (controller).
  * `<login>SW` (ex. `abenchelSW`), IP `192.168.56.111` : K3s en mode **agent** (worker).
* Ressources minimales : 1 CPU, 512 ou 1024 Mo de RAM.
* Connexion SSH sans mot de passe (`vagrant ssh abenchelS` le fait déjà).
* `kubectl` installé et fonctionnel ; `kubectl get nodes -o wide` doit montrer les **2 nœuds Ready**.

### Comment ça marche
Un agent K3s rejoint un server avec **deux informations** :
* `K3S_URL=https://192.168.56.110:6443` (6443 = port de l'API Kubernetes)
* `K3S_TOKEN` : un secret généré par le server, dans `/var/lib/rancher/k3s/server/node-token`.

Le problème : le worker doit lire un fichier qui est sur le server. Solution classique : le server copie le token dans le **dossier partagé** `/vagrant`, le worker le lit.

```bash
# server (extrait)
export INSTALL_K3S_EXEC="--node-ip=192.168.56.110 --flannel-iface=eth1 --write-kubeconfig-mode=644"
curl -sfL https://get.k3s.io | sh -
cp /var/lib/rancher/k3s/server/node-token /vagrant/token
```
```bash
# worker (extrait)
until [ -f /vagrant/token ]; do sleep 2; done   # le server doit avoir fini
export K3S_URL="https://192.168.56.110:6443"
export K3S_TOKEN="$(cat /vagrant/token)"
export INSTALL_K3S_EXEC="--node-ip=192.168.56.111 --flannel-iface=eth1"
curl -sfL https://get.k3s.io | sh -
```

### Pièges classiques
* **`--flannel-iface=eth1`** : Flannel (le réseau entre pods de nœuds différents) choisit par défaut l'interface de la route par défaut, donc `eth0` (NAT). Les pods des 2 nœuds ne se parleraient pas. **Vérifie le nom de l'interface** dans la VM avec `ip -br a` : il peut être différent (`enp0s8`...) selon la box, surtout sur arm64.
* **Ordre de démarrage** : Vagrant démarre les VM dans l'ordre du fichier. Mets le server en premier.
* **Token qui traîne** : supprime `p1/token` après `vagrant destroy`, et ajoute-le au `.gitignore` (c'est un secret).
* **arm64** : réutilise le même `if ARM64` que dans `p2/Vagrantfile`.

---

## 3.2 Partie 3 : K3d et Argo CD (GitOps)

### Ce qu'il faut
* **Pas de Vagrant.** Un script dans `p3/scripts/` qui installe tout ce qu'il faut (Docker, K3d, kubectl, éventuellement le CLI argocd) et crée le cluster.
* Deux **namespaces** :
  * `argocd` : Argo CD lui-même.
  * `dev` : l'application déployée **automatiquement** par Argo CD.
* Un **dépôt GitHub public** dont le nom contient le login d'un membre du groupe, contenant les YAML de l'appli.
* L'appli existe en **deux versions** (`v1` et `v2`). Soit l'image fournie `wil42/playground` (écoute sur le port **8888**), soit ta propre image publiée sur Docker Hub avec deux tags.
* Démonstration : `curl http://localhost:8888/` renvoie la v1 ; tu modifies le tag dans le dépôt GitHub (`v1` → `v2`), tu pushes, Argo CD synchronise, `curl` renvoie la v2.

### Les étapes
```bash
# 1. Cluster local (K3s dans Docker)
k3d cluster create iot

# 2. Namespaces
kubectl create namespace argocd
kubectl create namespace dev

# 3. Argo CD (manifeste officiel)
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl wait -n argocd --for=condition=available deployment --all --timeout=300s

# 4. Mot de passe admin initial
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo

# 5. Interface web d'Argo CD sur https://localhost:8080
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

Puis on dit à Argo CD quoi surveiller avec un objet **Application** :

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: playground
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/<toi>/<repo-avec-ton-login>.git
    targetRevision: HEAD
    path: .                     # dossier du dépôt qui contient les YAML
  destination:
    server: https://kubernetes.default.svc
    namespace: dev
  syncPolicy:
    automated:                  # synchronise tout seul, sans clic
      prune: true               # supprime ce qui a disparu de Git
      selfHeal: true            # annule les modifs faites à la main dans le cluster
```

Pour accéder à l'appli : `kubectl port-forward svc/<service> -n dev 8888:8888`, ou exposer le port à la création du cluster K3d.

Argo CD vérifie le dépôt toutes les ~3 minutes par défaut. Pour aller plus vite en démo : bouton **Refresh** dans l'interface, ou `argocd app sync playground`.

### Sur ton Mac M3 (arm64)
* K3d tourne dans **Docker Desktop**, qui est déjà installé chez toi. Pas de VirtualBox nécessaire pour P3.
* Les images d'Argo CD sont multi-arch : pas de souci.
* **`wil42/playground` n'existe qu'en amd64** (vérifié sur Docker Hub, tags `v1` et `v2`). Docker Desktop sait parfois émuler l'amd64, mais **dans K3d ce n'est pas garanti**. Solution sûre : construire ta propre image multi-arch (voir [chapitre 5](05-en-entreprise.md#53-images-multi-architecture)), ce qui est autorisé par le sujet.

---

## 3.3 Bonus : GitLab local

### Ce qu'il faut
* Installer **GitLab** dans le cluster, dans un namespace `gitlab`.
* Faire fonctionner la Partie 3 avec ce GitLab local au lieu de GitHub : Argo CD lit le dépôt hébergé sur le GitLab du cluster.

### Comment
* La voie habituelle est le **chart Helm officiel de GitLab**. **Helm** est le "gestionnaire de paquets" de Kubernetes : un chart = un paquet de YAML paramétrables.
* GitLab est **très lourd** (plusieurs Go de RAM, plusieurs minutes de démarrage). Il faut désactiver ce qui n'est pas nécessaire (runner, monitoring...) via les valeurs Helm, et prévoir au moins 8 Go pour Docker/la VM.
* Dans l'Application Argo CD, `repoURL` pointe vers l'adresse **interne** du service GitLab dans le cluster (`http://<service>.gitlab.svc...`), pas vers une URL publique.

Ce bonus n'est évalué que si les parties obligatoires sont **parfaites**. Finis P1 et P3 d'abord.

---

**Suite :** [4. Commandes et dépannage](04-commandes-debug.md)
