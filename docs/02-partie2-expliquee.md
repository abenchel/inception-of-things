# 2. La Partie 2 expliquée ligne par ligne

**Objectif du sujet :** une seule VM (`abenchelS`, IP `192.168.56.110`) avec K3s, 3 applications web, et un Ingress qui choisit l'appli selon le nom de domaine demandé :

| Requête               | Appli              | Replicas    |
| :--------------------- | :----------------- | :---------- |
| `Host: app1.com`     | app1               | 1           |
| `Host: app2.com`     | app2               | **3** |
| n'importe quoi d'autre | app3 (par défaut) | 1           |

---

## 2.1 Ce qui se passe quand tu tapes `vagrant up`

```text
1. Vagrant lit p2/Vagrantfile
2. Détecte l'architecture (uname -m) et choisit la box
3. Télécharge la box si elle n'est pas en cache
4. Demande à VirtualBox de créer la VM "abenchelS" (1 CPU, 1024 Mo)
5. Configure 2 cartes réseau : eth0 (NAT, Internet) + eth1 (192.168.56.110)
6. Démarre la VM, se connecte en SSH, monte p2/ dans /vagrant
7. Lance scripts/server.sh en root :
     a. installe curl
     b. installe K3s (mode server)
     c. attend que le nœud soit "Ready"
     d. applique les 4 fichiers YAML
8. Fin : K3s télécharge les images et démarre les pods (quelques secondes à 1 min)
```

---

## 2.2 `p2/Vagrantfile`

```ruby
HOST_ARCH = ENV.fetch("HOST_ARCH", `uname -m`.strip)
ARM64 = ["arm64", "aarch64"].include?(HOST_ARCH)
```

Un Vagrantfile est du **Ruby**. Les backticks `` `uname -m` `` exécutent la commande sur **ta machine** (pas dans la VM). `ENV.fetch` permet de forcer la valeur : `HOST_ARCH=amd64 vagrant up`.

```ruby
if ARM64
  config.vm.box = "bento/ubuntu-22.04"
else
  config.vm.box = "ubuntu-jammy-amd64"
  config.vm.box_url = "https://cloud-images.ubuntu.com/jammy/..."
end
```

* **amd64** : box officielle Ubuntu 22.04 ("jammy"), téléchargée depuis l'URL. `box` est juste le nom local qu'on lui donne.
* **arm64** : la box officielle n'existe pas en arm64 pour VirtualBox. `bento/ubuntu-22.04` (projet Bento, boxes Vagrant publiées par l'équipe Chef) existe en arm64. Vagrant 2.4+ choisit automatiquement la bonne architecture.

```ruby
config.vm.define "abenchelS" do |server|
```

Définit une machine nommée `abenchelS` (le sujet impose `<login>S`). Dans un Vagrantfile multi-machines (Partie 1), on aura deux blocs `define`.

```ruby
server.vm.hostname = "abenchelS"
server.vm.network "private_network", ip: "192.168.56.110"
```

Nom d'hôte de la VM (visible dans le prompt) et IP fixe sur le réseau privé (`eth1`). `192.168.56.0/24` est la plage autorisée par défaut par VirtualBox pour les réseaux host-only.

```ruby
server.vm.provider "virtualbox" do |vb|
  vb.name = "abenchelS"
  vb.memory = "1024"
  vb.cpus = "1"
end
```

Réglages propres à VirtualBox : nom affiché dans l'interface VirtualBox, RAM en Mo, nombre de CPU. Le sujet impose des ressources minimales ; 1024 Mo est le minimum confortable pour K3s + 5 pods.

```ruby
server.vm.provision "shell", path: "scripts/server.sh"
```

Après le démarrage, copie `server.sh` dans la VM et l'exécute **en root**. Il ne tourne qu'au premier `vagrant up` (ou avec `vagrant provision`).

---

## 2.3 `p2/scripts/server.sh`

```bash
#!/bin/bash
set -e
```

`set -e` : le script s'arrête à la première commande qui échoue. Sans ça, une erreur au début passerait inaperçue et la suite planterait de façon confuse.

```bash
apt-get update -y && apt-get install -y curl
```

Met à jour la liste des paquets et installe `curl` (nécessaire pour télécharger l'installeur K3s).

```bash
export INSTALL_K3S_EXEC="--node-ip=192.168.56.110 --write-kubeconfig-mode=644"
curl -sfL https://get.k3s.io | sh -
```

* `curl -sfL` : télécharge en silence (`-s`), échoue proprement sur erreur HTTP (`-f`), suit les redirections (`-L`).
* `| sh -` : exécute le script d'installation officiel. Sans variable `K3S_URL`, il installe K3s en **mode server** (control plane + nœud), et crée un service systemd `k3s`.
* `INSTALL_K3S_EXEC` : options passées à K3s.
  * `--node-ip=192.168.56.110` : **important**. Sans ça, K3s prendrait l'IP de `eth0` (NAT, `10.0.2.15`), qui est la même sur toutes les VM et injoignable depuis l'extérieur.
  * `--write-kubeconfig-mode=644` : rend `/etc/rancher/k3s/k3s.yaml` lisible par l'utilisateur `vagrant`, donc `kubectl` marche sans `sudo`.
* L'installeur crée aussi les commandes `kubectl` et `crictl` (liens vers le binaire `k3s`).

```bash
echo "alias k='kubectl'" >> /home/vagrant/.bashrc
```

Confort : `k get pods` au lieu de `kubectl get pods`.

```bash
until kubectl get nodes | grep -q " Ready "; do
  sleep 2
done
```

Attend que le nœud soit prêt avant d'appliquer les YAML. Les espaces autour de `" Ready "` évitent de matcher `NotReady`. (Une commande dans la condition d'un `until` n'arrête pas le script même avec `set -e`.)

```bash
if [ "$(uname -m)" = "aarch64" ]; then
  fix_image() { sed 's|hello-kubernetes:1.10|hello-kubernetes:1.11|' "$1"; }
else
  fix_image() { cat "$1"; }
fi

for f in app1 app2 app3 ingress; do
  fix_image "/vagrant/confs/$f.yaml" | kubectl apply -f -
done
```

* Ici `uname -m` tourne **dans la VM** (donc `aarch64` sur Mac, `x86_64` sur PC).
* Sur arm64, `sed` remplace le tag d'image à la volée ; sur amd64, `cat` renvoie le fichier tel quel.
* `kubectl apply -f -` : lit le YAML depuis l'entrée standard (`-`). `apply` est **idempotent** : le relancer ne crée pas de doublons, il met juste à jour.

```bash
timeout 300 sh -c 'until kubectl -n kube-system get deploy traefik >/dev/null 2>&1; do sleep 5; done'
kubectl -n kube-system rollout status deploy/traefik --timeout=300s
kubectl wait --for=condition=available deploy --all --timeout=300s
```

**Pourquoi ces lignes ont été ajoutées.** Le problème constaté : `vagrant up` se terminait, on lançait `curl 192.168.56.110` et on obtenait `Connection refused`. Le code n'était pas en cause, c'était une question de **timing** :

1. K3s démarre, le nœud passe `Ready`, le script applique les YAML et se termine. `vagrant up` rend la main.
2. Mais Traefik n'est **pas** encore là. K3s l'installe en arrière-plan avec deux jobs Helm (`helm-install-traefik-crd` puis `helm-install-traefik`). Ces jobs échouent souvent 3 ou 4 fois ("Required CRDs are missing") avant de réussir : c'est normal, ils réessaient. Compter environ 2 minutes.
3. Tant que Traefik et son `svclb-traefik` ne tournent pas, personne n'écoute sur le port 80 de `192.168.56.110`, d'où `Connection refused`.

Ce que fait chaque ligne :

* Ligne 1 : attend que le Deployment `traefik` **existe** (`kubectl get` renvoie une erreur tant qu'il n'est pas créé, `>/dev/null 2>&1` masque ces erreurs). `timeout 300` coupe au bout de 5 minutes pour ne pas bloquer à l'infini (cas d'une VM émulée trop lente, comme la VM libvirt dans Debian) : `set -e` fait alors échouer le provisionnement avec un message clair.
* Ligne 2 : `rollout status` attend que le pod Traefik soit réellement **prêt**, pas seulement créé.
* Ligne 3 : `kubectl wait --for=condition=available deploy --all` attend que les 3 applis (namespace `default`) aient leurs pods prêts (image téléchargée, conteneur démarré).

Résultat : quand `vagrant up` rend la main, le `curl` marche du premier coup.

---

## 2.4 `p2/confs/app1.yaml` (app2 et app3 sont identiques sauf nom, replicas, message)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-one
spec:
  replicas: 1                 # app2 : 3
  selector:
    matchLabels:
      app: app-one            # (A) le Deployment gère les pods avec ce label
  template:                   # modèle des pods à créer
    metadata:
      labels:
        app: app-one          # (B) doit correspondre à (A)
    spec:
      containers:
        - name: app-one
          image: paulbouwer/hello-kubernetes:1.10
          ports:
            - containerPort: 8080   # port écouté par l'appli dans le conteneur
          env:
            - name: MESSAGE         # variable lue par hello-kubernetes
              value: "Hello from app1."
---                           # séparateur : 2 objets dans un même fichier
apiVersion: v1
kind: Service
metadata:
  name: app-one               # nom DNS interne : app-one.default.svc.cluster.local
spec:
  selector:
    app: app-one              # (C) cible les pods avec ce label
  ports:
    - port: 80                # port du Service
      targetPort: 8080        # port du conteneur vers lequel il renvoie
```

Le Service n'a pas de `type` : c'est donc `ClusterIP`, joignable uniquement depuis le cluster. C'est voulu : l'extérieur passe par l'Ingress.

---

## 2.5 `p2/confs/ingress.yaml`

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: apps-ingress
spec:
  ingressClassName: traefik     # quel Ingress Controller doit appliquer ces règles
  rules:
    - host: app1.com            # si l'en-tête HTTP Host vaut app1.com
      http:
        paths:
          - path: /
            pathType: Prefix    # tous les chemins commençant par / (donc tous)
            backend:
              service:
                name: app-one   # -> Service app-one, port 80
                port:
                  number: 80
    - host: app2.com
      ...                       # -> app-two
    - http:                     # PAS de host : règle par défaut (attrape tout le reste)
        ...                     # -> app-three
```

---

## 2.6 Le chemin d'une requête

`curl -H "Host: app2.com" 192.168.56.110` :

```text
 Ta machine (Mac ou Debian)
   │  HTTP vers 192.168.56.110:80, en-tête "Host: app2.com"
   ▼
 VM abenchelS, interface eth1
   │  le port 80 du nœud est tenu par ServiceLB (pod svclb-traefik)
   ▼
 Pod Traefik (namespace kube-system)
   │  lit l'en-tête Host, cherche la règle Ingress correspondante -> Service app-two
   ▼
 Service app-two (ClusterIP, port 80)
   │  kube-proxy répartit entre les 3 pods qui ont le label app=app-two
   ▼
 Un des 3 pods app-two, port 8080
   │  hello-kubernetes affiche "Hello from app2." + le nom du pod
   ▼
 Réponse HTML
```

**À montrer en évaluation :** lance plusieurs fois `curl -H "Host: app2.com" 192.168.56.110 | grep pod` : le nom du pod change, ça prouve la répartition de charge entre les 3 replicas.

**Pourquoi `-H "Host: ..."` ?** `app1.com` n'existe pas dans le DNS. On envoie la requête à l'IP et on met le nom à la main dans l'en-tête. Pour un navigateur, il faut ajouter la ligne dans `/etc/hosts` (voir README).

---

## 2.7 Questions probables en défense (et réponses)

| Question                                          | Réponse courte                                                                                                                                                                               |
| :------------------------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Différence K3s / K8s ?                           | K3s est un Kubernetes certifié, emballé dans un seul binaire léger, avec SQLite au lieu d'etcd par défaut et des composants inclus (Traefik, ServiceLB, Flannel). Même API, mêmes YAML. |
| C'est quoi un Ingress ?                           | Des règles de routage HTTP (par nom de domaine / chemin) vers des Services. Appliquées par un Ingress Controller (Traefik ici).                                                             |
| Pourquoi un Service et pas directement le pod ?   | L'IP d'un pod change à chaque recréation. Le Service donne une adresse stable et répartit entre plusieurs pods.                                                                            |
| Comment le Service trouve ses pods ?              | Par le `selector` qui matche les `labels` des pods.                                                                                                                                       |
| Que se passe-t-il si je supprime un pod de app2 ? | Le ReplicaSet voit 2 pods au lieu de 3 et en recrée un immédiatement (`kubectl delete pod ...` puis `kubectl get pods -w`).                                                             |
| Pourquoi `--node-ip` ?                          | Pour que K3s utilise l'IP du réseau privé (eth1) et pas celle du NAT (eth0), identique sur toutes les VM.                                                                                   |
| Que fait `vagrant up` ?                         | Voir 2.1.                                                                                                                                                                                     |
| Quelle est la règle par défaut ?                | La règle sans `host` dans l'Ingress, qui envoie vers app3.                                                                                                                                 |
| Comment passer app1 à 2 replicas ?               | `kubectl scale deployment app-one --replicas=2`, ou modifier le YAML et `kubectl apply`.                                                                                                  |
| Où tourne Traefik ?                              | `kubectl get pods -n kube-system` : installé automatiquement par K3s.                                                                                                                      |

---

**Suite :** [3. Les autres parties du sujet (P1, P3, bonus)](03-sujet-complet.md)
