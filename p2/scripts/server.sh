#!/bin/bash
set -e

apt-get update -y && apt-get install -y curl

export INSTALL_K3S_EXEC="--node-ip=192.168.56.110 --write-kubeconfig-mode=644"
curl -sfL https://get.k3s.io | sh -

echo "alias k='kubectl'" >> /home/vagrant/.bashrc

until kubectl get nodes | grep -q " Ready "; do
  sleep 2
done

kubectl apply -f /vagrant/confs/app1.yaml
kubectl apply -f /vagrant/confs/app2.yaml
kubectl apply -f /vagrant/confs/app3.yaml
kubectl apply -f /vagrant/confs/ingress.yaml
