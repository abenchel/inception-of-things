# Part 3 explained

## The problem

Deploying by hand (`kubectl apply` after each change) is slow and easy to get wrong.
Nobody knows exactly what is running, and the cluster slowly drifts away from what the team thinks it is.

## The idea: GitOps

**A Git repository is the single source of truth.**
To change the app, you change a file in Git. A tool inside the cluster sees the change and applies it.
Nobody runs `kubectl apply` on the app anymore.

## What Part 3 builds

```
 GitHub repo (deployment.yaml)          your machine
        │                         ┌──────────────────────────────┐
        │  Argo CD polls the repo │  k3d cluster "iot"           │
        └────────────────────────►│                              │
                                  │  ns argocd : Argo CD         │
                                  │      │ applies manifests     │
                                  │      ▼                       │
                                  │  ns dev    : playground app  │
                                  └──────────────┬───────────────┘
                                                 │ port 8888
                                        curl localhost:8888
```

| Piece | Role |
|---|---|
| **k3d** | Runs a k3s cluster inside Docker containers. It is fast to create and delete, and needs no VM. |
| **Namespace `argocd`** | Holds Argo CD, the GitOps controller. |
| **Namespace `dev`** | Holds the app that Argo CD deploys. |
| **GitHub repo** | Contains `deployment.yaml`: a Deployment (`wil42/playground:v1`) and a LoadBalancer Service on port 8888. |
| **`confs/application.yaml`** | Tells Argo CD which repo and path to watch, and where to deploy it (`dev`). |
| **`-p 8888:8888@loadbalancer`** | Exposes the app on `localhost:8888` without a port-forward. |

Sync options in `application.yaml`:

- `automated`: syncs on its own, with no button to click.
- `prune: true`: anything removed from Git is removed from the cluster.
- `selfHeal: true`: a manual `kubectl edit` is reverted to match Git.

## The demo (what the evaluator checks)

1. `curl localhost:8888` returns `{"status":"ok", "message": "v1"}`.
2. In GitHub, change `wil42/playground:v1` to `v2` and push.
3. Argo CD detects the commit (polling, about 3 minutes by default) and rolls out the new pod.
4. `curl localhost:8888` now returns `v2`. Nobody touched the cluster.

## How to run it

| Command | What it does |
|---|---|
| `make install` | Installs Docker, kubectl and k3d. |
| `make` | Creates the cluster, the namespaces, Argo CD and the Application. |
| `make password` / `make ui` | Shows the Argo CD admin password / opens the UI on https://localhost:8080. |
| `make app` | Runs `curl localhost:8888`. |
| `make clean` | Deletes the cluster. |
| `make fclean` | Also uninstalls the tools. |
