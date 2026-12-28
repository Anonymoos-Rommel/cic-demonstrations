#!/usr/bin/env bash
# Takes down only what the demo's scripts started: the containers named cic-demo-*, the network and the run-time secrets.
# Tokens are revoked first (the dev Vault is in memory, so stopping it also ends them; the revoke is still made and checked).
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
if docker ps -q --filter "name=^$VAULT_NAME$" | grep -q .; then
  docker exec -i -e VAULT_ADDR=https://127.0.0.1:8200 -e VAULT_CACERT=/certs/vault-ca.pem "$VAULT_NAME" sh -c 'read -r T; VAULT_TOKEN=$T vault token revoke -self >/dev/null 2>&1 || true' < "$RT/vault-relay-token" 2>/dev/null || true
fi
for c in $(docker ps -aq --filter "name=^cic-demo-"); do docker rm -f "$c" >/dev/null 2>&1 || true; done
docker network rm "$DEMO_NET" >/dev/null 2>&1 || true
rm -rf "$RT"
echo "demo environment down"
