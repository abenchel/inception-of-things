#!/bin/bash
# Undoes setup.sh: deleting the cluster removes the namespaces, Argo CD, Gitea and the app.
k3d cluster delete iot-bonus
