S = scripts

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
	kubectl get all -n argocd
	kubectl get all -n dev

password:
	kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

ui:
	kubectl port-forward svc/argocd-server -n argocd 8080:443

app:  # app is exposed through the k3d load balancer, no port-forward needed
	curl -s localhost:8888; echo

.PHONY: all install setup clean fclean re status password ui app
