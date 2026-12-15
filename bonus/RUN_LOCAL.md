# Bonus: run and test on this machine (no Vagrant)

Everything runs on the host: k3d puts the cluster in Docker containers.
Run every command from the `bonus/` folder:

```bash
cd ~/cursus/k3s_tutorial/bonus
```

---

## 0. Check the tools

They are already installed on this machine. Skip `make install` unless one of these fails:

```bash
docker --version
kubectl version --client
k3d version
helm version
git --version
```

If one is missing: `make install` (uses sudo, Debian only).

---

## 1. Free some RAM (optional)

Gitea itself needs about 200 MB; Argo CD and k3s need about 1.5 GB more. If the machine is short on RAM, stop what you don't need.
Nothing is deleted; it all restarts at step 7.

```bash
k3d cluster list                      # other k3d clusters (dev, iot, ...)
k3d cluster stop dev iot              # stop the ones you don't need now
docker ps                             # other containers (e.g. music-room)
docker stop music-room-backend-1 music-room-mailpit-1 music-room-db-1
sudo systemctl stop k3s               # system k3s, if running
free -h                               # aim for 2 GB+ "available"
```

---

## 2. Start from a clean state (optional)

A previous run may have left an `iot-bonus` cluster behind. To start over:

```bash
make clean            # = k3d cluster delete iot-bonus
```

---

## 3. Build the lab

```bash
make setup
```

It runs in this order (a few minutes, mostly image downloads):
1. k3d cluster `iot-bonus` (ports 8888 = app, 8080 = Gitea).
2. Namespaces `argocd`, `dev`, `gitea`.
3. Argo CD.
4. Gitea (official Helm chart, one pod, SQLite).
5. Private Gitea repo `root/playground` with `deployment.yaml` pushed into it.
6. Argo CD application `playground`, which watches the local Gitea.

Follow progress from another terminal:

```bash
eval $(make -s env)                   # plain kubectl now targets iot-bonus
kubectl get pods -A -w
```

### If the app pod stays in `ImagePullBackOff`

This happened during the test run: Docker Hub timed out and the cluster gave up pulling `wil42/playground`.
It is a network problem, not a config problem. Pull the images on the host and load them into the cluster:

```bash
docker pull wil42/playground:v1
docker pull wil42/playground:v2
k3d image import wil42/playground:v1 wil42/playground:v2 -c iot-bonus
kubectl -n dev delete pod -l app=playground       # recreated right away, image now local
```

If `docker pull` also times out, check your network first (VPN, DNS, Wi-Fi), then retry.

---

## 4. Check the lab works

```bash
make status           # namespaces argocd, dev, gitea + their pods
make sync-status      # expected: playground   Synced   Healthy
make app              # expected: {"status":"ok", "message": "v1"}
```

All pods should be `Running`.

### Open the web interfaces

**Gitea**
```bash
make gitea-password                   # user: root
```
Open http://gitea.localhost:8080, **Sign In**. You should see the private repo `root/playground` with `deployment.yaml` in it.
If `gitea.localhost` doesn't load, run `make gitea-ui` (keep it open) and open http://localhost:3000 instead.

**Argo CD**
```bash
make argocd-password                  # user: admin
make argocd-ui                        # keep this terminal open
```
Open https://localhost:8443 and accept the self-signed certificate.
The `playground` app should be Synced/Healthy, with its repo URL pointing to `gitea-http.gitea.svc...`, not GitHub.

### Proof for the evaluation

```bash
kubectl get ns                                     # gitea namespace exists
kubectl get pods -n gitea
kubectl -n argocd get application playground -o jsonpath='{.spec.source.repoURL}'; echo
kubectl -n gitea get deploy gitea -o jsonpath='{.spec.template.spec.containers[0].image}'; echo   # Gitea version (1.27.0)
```

---

## 5. Test GitOps: v1 -> v2

### a) Scripted test

```bash
make bump V=v2        # clones from Gitea, edits the tag, commits, pushes, waits for Argo CD
make app              # expected: {"status":"ok", "message": "v2"}
make bump V=v1        # back to v1
```

### b) Manual test (the way to show it during the evaluation)

1. In Gitea (http://gitea.localhost:8080), open `root/playground`, then `deployment.yaml`, then the pencil icon (**Edit File**).
2. Change `wil42/playground:v1` to `wil42/playground:v2`, then **Commit Changes**.
3. Argo CD checks Git about every 3 minutes. To skip the wait:
   ```bash
   make refresh
   ```
4. Watch the rollout:
   ```bash
   make sync-status
   kubectl get pods -n dev -w           # old pod terminates, new one starts
   ```
5. Check:
   ```bash
   make app                             # {"status":"ok", "message": "v2"}
   kubectl -n dev get deploy playground -o jsonpath='{..image}'; echo
   ```

You can also click **Refresh** on the app in the Argo CD UI instead of `make refresh`.

---

## 6. Clean up

```bash
make clean            # deletes the iot-bonus cluster (Argo CD, Gitea, app, everything in it)
```

Don't run `make fclean` unless you mean it: it deletes **all** k3d clusters (not only this one) and uninstalls k3d, Helm and kubectl. Docker is left alone.

---

## 7. Restart what you stopped in step 1

```bash
k3d cluster start dev iot
docker start music-room-db-1 music-room-mailpit-1 music-room-backend-1
sudo systemctl start k3s
```

---

## Troubleshooting

| Symptom | Check | Likely cause / fix |
|---|---|---|
| Gitea pod `Pending` | `kubectl -n gitea describe pod <name>` (Events) | Not enough RAM or PVC not bound: go back to step 1 |
| Pod `OOMKilled` or many restarts | `kubectl -n gitea get pods` | Free more RAM, or raise `resources.limits.memory` in `confs/gitea-values.yaml` |
| `ImagePullBackOff` | `kubectl -n <ns> describe pod <name>` | Network to the registry: see the fix in step 3 |
| App `Synced` but not `Healthy` | `kubectl get pods -n dev` | Usually the image pull above |
| Argo CD shows a repo error | `kubectl -n argocd get secret gitea-playground-repo` | Re-run `bash scripts/push-repo.sh` |
| `make bump`: "Gitea not reachable" | `make status` | Gitea pod not ready yet: wait, then retry |
