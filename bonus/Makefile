S       = scripts
CLUSTER = iot-bonus

# Every kubectl below targets the bonus k3d cluster, never a system k3s or another cluster.
# (Evaluated lazily, so 'make install' works before k3d exists.)
KCFG    = $(shell k3d kubeconfig write $(CLUSTER) 2>/dev/null)
KC      = KUBECONFIG=$(KCFG) kubectl
# port-forward bind address. In the Vagrant VM: make argocd-ui ADDR=0.0.0.0
ADDR   ?= 127.0.0.1
# version for 'make bump'
V      ?= v2

all: setup

install:
	bash $(S)/install.sh

setup:
	bash $(S)/setup.sh

clean:
	bash $(S)/teardown.sh

fclean: clean
	bash $(S)/uninstall.sh

re: clean setup

status:
	$(KC) get ns argocd dev gitea
	$(KC) get pods -n argocd
	$(KC) get all -n dev
	$(KC) get all -n gitea

argocd-password:
	@$(KC) -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

argocd-ui:  # https://localhost:8443  (user: admin)
	$(KC) port-forward --address $(ADDR) svc/argocd-server -n argocd 8443:443

app:  # exposed through the k3d load balancer, no port-forward needed
	curl -s localhost:8888; echo

gitea-password:  # user: root
	@$(KC) -n gitea get secret gitea-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

gitea-ui:  # fallback if gitea.localhost does not resolve: open http://localhost:3000
	$(KC) port-forward --address $(ADDR) svc/gitea-http -n gitea 3000:3000

sync-status:
	$(KC) -n argocd get application playground

# Demo: commit a new version to the local Gitea and watch Argo CD deploy it (make bump V=v1 to go back)
bump:
	bash $(S)/bump.sh $(V)

# Ask Argo CD to check Git now instead of waiting for its ~3 min poll (after a manual edit in Gitea)
refresh:
	$(KC) -n argocd annotate application playground argocd.argoproj.io/refresh=normal --overwrite

# Print the export line to use plain kubectl in your shell:  eval $$(make -s env)
env:
	@echo export KUBECONFIG=$(KCFG)

.PHONY: all install setup clean fclean re status argocd-password argocd-ui app env \
	gitea-password gitea-ui sync-status bump refresh
