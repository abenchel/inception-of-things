#!/bin/bash
# Undoes setup.sh: deleting the cluster removes the namespaces, Argo CD and the app with it.
k3d cluster delete iot
