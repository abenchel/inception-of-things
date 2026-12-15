# Documentation Inception-of-Things (IoT)

Guide d'apprentissage en français pour **comprendre** le projet, le **défendre** en évaluation à 1337, et **réutiliser** ces compétences au travail.

> Le [README principal](../README.md) (en anglais) reste le guide d'installation : VM Debian, VirtualBox, Vagrant, et la section Mac M3 (arm64).

## Parcours de lecture

| # | Chapitre | Pour quoi faire | Temps |
| :--- | :--- | :--- | :--- |
| 1 | [Les concepts de base](01-concepts.md) | Comprendre VM, Vagrant, conteneurs, Kubernetes, K3s, Argo CD | 45 min |
| 2 | [La Partie 2 ligne par ligne](02-partie2-expliquee.md) | Comprendre chaque ligne du code actuel + questions de défense | 30 min |
| 3 | [Le sujet complet : P1, P3, Bonus](03-sujet-complet.md) | Savoir quoi construire ensuite et les pièges à éviter | 30 min |
| 4 | [Commandes et dépannage](04-commandes-debug.md) | Aide-mémoire à garder ouvert pendant que tu travailles | référence |
| 5 | [Utiliser tout ça en entreprise](05-en-entreprise.md) | Ce qui se transfère au travail, ce qui change en production | 20 min |

**Conseil :** lis le chapitre 1, puis lance la Partie 2 (`cd p2 && vagrant up`) et suis le chapitre 2 en tapant les commandes en même temps. On comprend Kubernetes en cassant des choses : supprime un pod, change un label, regarde ce qui se passe.

## État du projet

| Partie | État | Testé sur |
| :--- | :--- | :--- |
| P1 | À faire | |
| P2 | Fait | amd64 (école) ; arm64 (Mac M3) : syntaxe validée, pas encore lancé en entier |
| P3 | À faire | |
| Bonus | À faire | |

Mets ce tableau à jour au fur et à mesure.

## Limites de cette documentation

* Le chapitre 3 décrit le sujet **de mémoire** : le PDF officiel de l'intra fait foi.
* Les versions (K3s, Traefik, Argo CD, boxes Vagrant) évoluent. Les commandes sont celles en vigueur fin 2026 ; en cas d'écart, la documentation officielle de chaque outil a raison.
* Les faits vérifiés pendant la rédaction : `hello-kubernetes:1.10` et `wil42/playground:v1/v2` sont **amd64 uniquement**, `hello-kubernetes:1.11` est **multi-arch**, `bento/ubuntu-22.04` existe en **arm64 pour VirtualBox** (vérifié sur Docker Hub et Vagrant Cloud, décembre 2026).
