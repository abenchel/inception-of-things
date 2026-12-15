# 1. Les concepts de base

Ce chapitre explique **chaque brique** du projet, de la plus basse (le matériel) à la plus haute (Argo CD). Lis-le dans l'ordre : chaque notion s'appuie sur la précédente.

```text
 ┌──────────────────────────────────────────────┐
 │  Argo CD (GitOps)              -> Partie 3   │  "ce qui est dans Git = ce qui tourne"
 ├──────────────────────────────────────────────┤
 │  Kubernetes (K3s / K3d)        -> Parties 1-3│  orchestre les conteneurs
 ├──────────────────────────────────────────────┤
 │  Conteneurs (containerd/Docker)              │  emballe une appli + ses dépendances
 ├──────────────────────────────────────────────┤
 │  VM Linux (Ubuntu)             -> Parties 1-2│  un "faux ordinateur"
 ├──────────────────────────────────────────────┤
 │  Hyperviseur (VirtualBox) + Vagrant          │  crée et pilote les VM
 ├──────────────────────────────────────────────┤
 │  Ton matériel : PC amd64 ou Mac M3 arm64     │
 └──────────────────────────────────────────────┘
```

---

## 1.1 Machine virtuelle (VM) et hyperviseur

Une **VM** est un ordinateur simulé par logiciel : elle a son propre CPU virtuel, sa RAM, son disque et son propre noyau Linux. Le logiciel qui fait tourner les VM s'appelle un **hyperviseur** (ici **VirtualBox**).

* **Avantage :** isolation totale. Tu peux casser la VM, la détruire, la recréer sans toucher ta machine.
* **Inconvénient :** lourd. Chaque VM embarque un OS complet (plusieurs centaines de Mo de RAM juste pour démarrer).

**Virtualisation imbriquée (nested)** : à l'école, tu lances une VM Debian, et *dans* cette VM tu lances d'autres VM (celles de Vagrant). Il faut alors activer `Nested VT-x/AMD-V` pour que le CPU virtuel de Debian sache lui-même virtualiser. Sur ton Mac, il n'y a pas d'imbrication : les VM tournent directement sur macOS.

## 1.2 Architecture CPU : amd64 vs arm64

Un programme compilé ne tourne que sur le type de processeur pour lequel il a été compilé.

| Nom | Aussi appelé | Où |
| :--- | :--- | :--- |
| `amd64` | `x86_64`, x64 | PC Intel/AMD, l'iMac de l'école, la plupart des serveurs |
| `arm64` | `aarch64`, ARMv8 | Mac M1/M2/M3, Raspberry Pi 4/5, serveurs Graviton (AWS) |

Ça concerne **trois choses** dans ce projet :
1. **La box Vagrant** (l'image de la VM) doit être compilée pour ton CPU.
2. **VirtualBox** sur Mac ne peut lancer que des VM arm64 (pas d'émulation x86).
3. **Les images de conteneurs** : une image peut exister pour une seule architecture, ou être **multi-arch** (un "index" qui pointe vers une version par architecture). Exemple vécu : `paulbouwer/hello-kubernetes:1.10` n'existe qu'en amd64, `1.11` existe en amd64 **et** arm64.

Pour savoir où tu es : `uname -m` (`x86_64` ou `arm64`/`aarch64`).

## 1.3 Vagrant

**Vagrant** est un outil qui décrit des VM dans un fichier texte (`Vagrantfile`) et les crée avec une commande (`vagrant up`). C'est de l'**Infrastructure as Code** : la machine est reproductible, versionnée dans Git.

| Mot | Sens |
| :--- | :--- |
| **Box** | L'image de base de la VM (un Ubuntu pré-installé). Téléchargée une fois, puis en cache (`vagrant box list`). |
| **Provider** | L'hyperviseur utilisé (`virtualbox`, `vmware_desktop`, `parallels`...). |
| **Provisioner** | Ce qui configure la VM après démarrage. Ici `shell` : un script bash lancé en root. |
| **Synced folder** | Le dossier du `Vagrantfile` est monté dans la VM sous `/vagrant`. C'est comme ça que `server.sh` trouve `/vagrant/confs/app1.yaml`. |
| **NAT (eth0)** | Interface réseau créée automatiquement : donne Internet à la VM. Toutes les VM ont la même IP NAT (`10.0.2.15`), on ne peut donc pas l'utiliser pour qu'elles se parlent. |
| **private_network (eth1)** | Réseau "host-only" entre ta machine et les VM, avec une IP fixe (`192.168.56.110`). C'est l'IP qu'on utilise pour tout. |

Cycle de vie : `vagrant up` (crée + démarre + provisionne) → `vagrant ssh` (entrer) → `vagrant halt` (éteindre) → `vagrant destroy -f` (supprimer). `vagrant provision` relance seulement le script.

## 1.4 Conteneurs et images

Un **conteneur** isole un processus (son système de fichiers, son réseau, ses processus visibles) **sans** simuler une machine : il partage le noyau Linux de l'hôte. Il démarre en millisecondes et pèse quelques Mo.

* **Image** : le modèle figé (fichiers + commande de démarrage). Ex : `paulbouwer/hello-kubernetes:1.10`.
* **Registry** : le "magasin" d'images (Docker Hub par défaut).
* **Tag** : la version (`:1.10`). Éviter `:latest` en vrai : on ne sait plus ce qui tourne.
* **Runtime** : le logiciel qui lance les conteneurs. Docker sur ton Mac, **containerd** dans K3s.

> VM = un appartement complet avec ses murs et sa plomberie. Conteneur = une chambre dans une colocation : murs à soi, mais plomberie (le noyau) partagée.

## 1.5 Kubernetes : le problème qu'il résout

Lancer un conteneur, c'est facile. En faire tourner **des centaines**, sur **plusieurs machines**, les redémarrer s'ils plantent, les mettre à jour sans coupure, leur donner une adresse stable : c'est ça que fait **Kubernetes** (abrégé **K8s**).

Le principe central : **l'état désiré**. Tu ne dis pas "lance 3 conteneurs", tu dis "je **veux** 3 copies de cette appli". Kubernetes compare en permanence ce que tu veux avec ce qui tourne, et corrige l'écart (c'est la **boucle de réconciliation**). Si un pod meurt, il en recrée un. Tu peux le tester : `kubectl delete pod <un-pod-de-app-two>` puis `kubectl get pods`.

### Les composants d'un cluster

```text
            CONTROL PLANE (le "cerveau", nœud server)
 ┌────────────────────────────────────────────────────────────┐
 │ kube-apiserver  : la porte d'entrée, tout passe par lui     │
 │ etcd / SQLite   : la base de données de l'état du cluster   │
 │ scheduler       : choisit sur quel nœud placer chaque pod   │
 │ controller-mgr  : les boucles de réconciliation             │
 └────────────────────────────────────────────────────────────┘
            ▲ kubectl (toi)            ▲
            │                          │
 ┌──────────┴──────────┐    ┌──────────┴──────────┐
 │ NŒUD (worker/agent) │    │ NŒUD (worker/agent) │
 │ kubelet : lance les │    │ kubelet             │
 │   pods sur ce nœud  │    │ containerd          │
 │ containerd          │    │ kube-proxy          │
 │ kube-proxy : réseau │    │                     │
 │   des Services      │    │                     │
 └─────────────────────┘    └─────────────────────┘
```

Dans la Partie 1, la VM `loginS` est le control plane et `loginSW` est un worker. Dans la Partie 2, une seule VM fait les deux.

### Les objets Kubernetes à connaître

Tout objet est décrit en **YAML** avec toujours la même forme :

```yaml
apiVersion: apps/v1      # quelle version de l'API gère ce type d'objet
kind: Deployment         # le type d'objet
metadata:                # identité : nom, namespace, labels
  name: app-one
spec:                    # l'état désiré
  ...
```

| Objet | Rôle | Analogie |
| :--- | :--- | :--- |
| **Pod** | La plus petite unité : 1 (ou plusieurs) conteneur(s) qui partagent une IP. Éphémère : son IP change s'il est recréé. | Un employé |
| **ReplicaSet** | Garantit qu'il y a N pods identiques. Créé automatiquement par le Deployment, tu ne le touches pas. | Le chef d'équipe qui compte les présents |
| **Deployment** | Décrit l'appli (image, nombre de copies) et gère les mises à jour progressives (rolling update). **C'est ce que tu écris.** | Le contrat RH : "il faut 3 personnes à ce poste" |
| **Service** | Une IP et un nom DNS **stables** devant un groupe de pods. Répartit le trafic entre eux. | Le standard téléphonique de l'équipe |
| **Ingress** | Règles de routage HTTP depuis l'extérieur : "si Host = app1.com, envoyer au Service app-one". | L'accueil de l'immeuble qui oriente les visiteurs |
| **Ingress Controller** | Le programme qui applique réellement les règles Ingress (ici **Traefik**). Sans lui, un Ingress ne fait rien. | La personne à l'accueil |
| **Namespace** | Un dossier logique pour ranger les objets (`default`, `kube-system`, `argocd`, `dev`). | Les étages de l'immeuble |
| **ConfigMap / Secret** | Configuration / données sensibles injectées dans les pods. | Le casier de l'employé |

Types de **Service** :
* `ClusterIP` (défaut, utilisé en Partie 2) : accessible seulement **dans** le cluster.
* `NodePort` : ouvre un port (30000-32767) sur chaque nœud.
* `LoadBalancer` : demande une IP externe (dans le cloud, ou via **ServiceLB** dans K3s).

### Labels et selectors : le lien entre tout

Les objets ne se trouvent pas par leur nom mais par leurs **labels** (étiquettes clé/valeur). C'est le point qui fait le plus d'erreurs :

```text
Deployment app-one
  spec.selector.matchLabels: app=app-one   ──┐ "je gère les pods qui ont ce label"
  spec.template.metadata.labels: app=app-one ◄┘ "les pods que je crée auront ce label"

Service app-one
  spec.selector: app=app-one  ──► envoie le trafic à tous les pods avec ce label
```

Si un seul de ces trois labels est mal écrit, le Deployment refuse de se créer ou le Service n'a aucune cible (`kubectl get endpoints app-one` est vide).

## 1.6 Les "saveurs" de Kubernetes

| Nom | Ce que c'est | Où on l'utilise |
| :--- | :--- | :--- |
| **Kubernetes "vanilla"** (kubeadm) | La version officielle complète, composants séparés. | Apprentissage avancé, on-premise |
| **K3s** (Rancher/SUSE) | Kubernetes certifié dans **un seul binaire** léger. Remplace etcd par SQLite par défaut, inclut containerd, Flannel (réseau), CoreDNS, **Traefik** (Ingress), **ServiceLB** (LoadBalancer), local-path (stockage). | Parties 1 et 2, edge/IoT, petits serveurs, Raspberry Pi |
| **K3d** | K3s qui tourne **dans des conteneurs Docker** au lieu de VM. Un cluster se crée en ~20 secondes. | Partie 3, dev local, CI |
| **minikube, kind** | Autres clusters locaux de dev. | Dev local |
| **EKS, GKE, AKS** | Kubernetes géré par AWS, Google, Azure : ils gèrent le control plane pour toi. | Production cloud |

Les fichiers YAML, `kubectl` et les concepts sont **identiques** partout. C'est pour ça que ce projet est utile au-delà de l'école.

## 1.7 kubectl et kubeconfig

**kubectl** est le client en ligne de commande : il envoie des requêtes à l'`apiserver`. Il sait à quel cluster parler grâce au fichier **kubeconfig** (adresse du cluster + certificats).

* Dans K3s : `/etc/rancher/k3s/k3s.yaml`. L'option `--write-kubeconfig-mode=644` le rend lisible sans `sudo`.
* Ailleurs : `~/.kube/config` par défaut, ou la variable `KUBECONFIG`.
* `kubectl config get-contexts` : voir les clusters connus.

## 1.8 GitOps et Argo CD (Partie 3)

**GitOps** : le dépôt Git est la **source de vérité**. On ne fait plus `kubectl apply` à la main : on modifie le YAML dans Git, et un outil dans le cluster s'aligne tout seul dessus.

**Argo CD** est cet outil. Il tourne dans le cluster (namespace `argocd`), surveille un dépôt Git, et applique les changements. Avantages :
* Historique complet (qui a changé quoi, quand) grâce à Git.
* Retour arrière = `git revert`.
* Si quelqu'un modifie le cluster à la main, Argo CD le détecte ("OutOfSync") et peut le corriger.

---

**Suite :** [2. La Partie 2 expliquée ligne par ligne](02-partie2-expliquee.md)
