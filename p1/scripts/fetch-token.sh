#!/bin/sh
# Runs on the HOST (called by a Vagrant trigger before the worker is provisioned).
# Reads the real node token from the server and saves it to the given file.
# Usage: fetch-token.sh <token-file>
TOKEN_FILE="$1"

# vagrant ssh must run from the project folder
cd "$(dirname "$TOKEN_FILE")" || exit 1

# The old file is deleted first, so a stale token is never reused.
# If the server is down, the file stays empty and the worker script
# stops with a clear error.
rm -f "$TOKEN_FILE"
vagrant ssh mben-jadS -c "sudo cat /var/lib/rancher/k3s/server/node-token" 2>/dev/null > "$TOKEN_FILE"
chmod 600 "$TOKEN_FILE"
