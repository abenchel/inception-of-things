IP = 192.168.56.110

all: up

# Installs VirtualBox + Vagrant on the host (Debian/Ubuntu), same script as p1. Then: make up
install:
	bash ../p1/scripts/install.sh

up:
	vagrant up

status:
	vagrant ssh abenchelS -c "kubectl get all,ingress"

# Each host header should reach its app; no header falls back to app3
test:
	curl -s -H 'Host: app1.com' $(IP) | grep -o 'app-one[^<]*' | head -1
	curl -s -H 'Host: app2.com' $(IP) | grep -o 'app-two[^<]*' | head -1
	curl -s $(IP) | grep -o 'app-three[^<]*' | head -1

clean:
	vagrant destroy -f

re: clean up

.PHONY: all install up status test clean re
