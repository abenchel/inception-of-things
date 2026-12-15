# 5. Utiliser tout ça en entreprise

Ce projet est une version **école** d'un vrai savoir-faire. Ce chapitre sépare ce qui se transfère tel quel au travail de ce qui change en production.

> Ce chapitre ne suppose rien sur l'infrastructure de ton entreprise. Avant de proposer quoi que ce soit, renseigne-toi sur ce qui existe déjà (cloud ? serveurs sur site ? équipe infra ?) et sur les règles internes de sécurité.

---

## 5.1 Ce qui se transfère directement

| Appris ici | En entreprise |
| :--- | :--- |
| YAML Deployment / Service / Ingress | **Identique** sur tout cluster Kubernetes (EKS, GKE, AKS, K3s, OpenShift...) |
| `kubectl` et la méthode de debug du chapitre 4 | Utilisé tous les jours |
| Labels / selectors, namespaces | Base de l'organisation des équipes et environnements (`dev`, `staging`, `prod`) |
| Vagrant = machine décrite en code | Même idée en plus grand : **Terraform**, Ansible (Infrastructure as Code) |
| Argo CD / GitOps (P3) | Pratique standard pour déployer sur Kubernetes ; Argo CD et Flux sont les deux outils courants |
| K3s | Utilisé en production pour l'**edge** (machines sur site, petits serveurs, passerelles IoT) grâce à sa légèreté |
| Gestion amd64 / arm64 | De plus en plus fréquent : Mac des développeurs en arm64, serveurs ARM moins chers dans le cloud, matériel embarqué |

## 5.2 Ce que la Partie 2 ne fait pas (et qu'on ferait en production)

| Manque | Pourquoi c'est important | Comment |
| :--- | :--- | :--- |
| **Plusieurs nœuds / haute dispo** | 1 VM = si elle tombe, tout tombe | ≥ 3 nœuds server (K3s avec etcd embarqué, `--cluster-init`) ou un Kubernetes géré |
| **requests / limits** | Sans ça, un pod peut manger toute la RAM du nœud | `resources: { requests: {cpu, memory}, limits: {memory} }` dans chaque conteneur |
| **Sondes de santé** | Kubernetes ne sait pas si l'appli répond vraiment | `readinessProbe` (prêt à recevoir du trafic ?) et `livenessProbe` (encore vivant ?) |
| **HTTPS** | Le trafic est en clair | **cert-manager** + Let's Encrypt, section `tls:` dans l'Ingress |
| **Secrets** | Mots de passe en clair dans Git = fuite | Objets `Secret` + chiffrement (Sealed Secrets, SOPS, ou un coffre type Vault / gestionnaire du cloud) |
| **Paramétrage par environnement** | Copier-coller les YAML pour dev/prod = erreurs | **Helm** (charts) ou **Kustomize** (overlays) |
| **Monitoring / logs** | Savoir qu'il y a un problème avant les utilisateurs | Prometheus + Grafana (métriques), Loki ou ELK (logs) |
| **Images figées** | `:latest` ou un tag réécrit = on ne sait plus ce qui tourne | Tags immuables (`v1.4.2`, hash du commit), voire digest `@sha256:...` |
| **Droits d'accès** | Tout le monde admin = risque | **RBAC** (rôles par namespace), un kubeconfig par personne |
| **Réseau** | Tous les pods se parlent par défaut | `NetworkPolicy` |
| **Sauvegardes** | Perte de l'état du cluster ou des volumes | Snapshots etcd (K3s : `k3s etcd-snapshot`), Velero |

## 5.3 Images multi-architecture

Le problème rencontré avec `hello-kubernetes:1.10` arrive aussi en entreprise : un développeur sur Mac M-series construit une image arm64, le serveur amd64 ne peut pas la lancer (ou l'inverse). La solution : publier une seule image pour les deux.

```bash
# une seule fois : créer un builder multi-plateforme
docker buildx create --use

# construire et pousser pour les deux architectures sous un seul tag
docker buildx build --platform linux/amd64,linux/arm64 -t <user>/<app>:v1 --push .

# vérifier
docker buildx imagetools inspect <user>/<app>:v1
```

En CI (GitHub Actions, GitLab CI), on fait la même chose à chaque push, pour que l'image soit toujours multi-arch.

## 5.4 Le flux de travail type en entreprise (GitOps)

```text
 Dev pousse du code ──► CI : tests + build image multi-arch + push vers le registry
                                   │
                                   ▼
               CI met à jour le tag d'image dans le dépôt "config" (YAML / Helm)
                                   │
                                   ▼
               Argo CD voit le changement ──► déploie sur dev, puis staging, puis prod
                                   │
                                   ▼
               Monitoring : si ça casse ──► git revert ──► Argo CD revient en arrière
```

C'est exactement la Partie 3, avec en plus la CI et plusieurs environnements.

## 5.5 Pour aller plus loin

* **Documentation officielle Kubernetes** : kubernetes.io/docs (section "Concepts", puis "Tasks").
* **Documentation K3s** : docs.k3s.io (installation, options du server et de l'agent, haute dispo).
* **Documentation Argo CD** : argo-cd.readthedocs.io.
* **Certifications** (si l'entreprise valorise ça) : CKAD (développeur Kubernetes), puis CKA (administrateur). Elles sont pratiques (on tape des commandes), et ce projet en couvre une bonne partie des bases.
* **Exercice utile** : refaire la Partie 2 avec Helm (un chart avec `replicas` et `message` en paramètres), puis la déployer via Argo CD.

---

**Retour :** [Sommaire](README.md)
