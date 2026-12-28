#!/usr/bin/env bash
# A throw-away in-memory dev Vault WITH TLS on the isolated network (the relay refuses a plain-http Vault address, and the demo does not
# turn TLS verification off): an RSA transit key for the synthetic provider signature and an ECDSA key for the ProofTrace recorder.
# The root token is generated here and kept in $RT/vault-root-token (0600); the relay gets a narrow token (sign on those two keys only),
# kept in $RT/vault-relay-token. Nothing is written to the repository or to an image. This Vault, its keys and its CA are synthetic and
# separate from the real CIC trust chain.
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
"$(dirname "$0")/net-up.sh" >/dev/null
docker rm -f "$VAULT_NAME" >/dev/null 2>&1 || true
umask 077
openssl rand -hex 24 > "$RT/vault-root-token"
docker run -d --rm --name "$VAULT_NAME" --network "$DEMO_NET" --ip "$VAULT_IP" --network-alias vault --cap-add IPC_LOCK --log-driver none \
  --tmpfs /certs:mode=1777 -e "VAULT_DEV_ROOT_TOKEN_ID=$(cat "$RT/vault-root-token")" "$VAULT_IMAGE" \
  server -dev -dev-tls -dev-tls-cert-dir=/certs -dev-tls-san=vault -dev-listen-address=0.0.0.0:8200 >/dev/null
vexec() { docker exec -i -e VAULT_ADDR=https://127.0.0.1:8200 -e VAULT_CACERT=/certs/vault-ca.pem "$VAULT_NAME" sh -c 'VAULT_TOKEN=$(head -n1) vault "$@"' sh "$@" < "$RT/vault-root-token"; }
for _ in $(seq 1 40); do vexec status >/dev/null 2>&1 && break; sleep 0.5; done
vexec status >/dev/null
docker exec "$VAULT_NAME" cat /certs/vault-ca.pem > "$RT/vault-ca.pem"
vexec secrets enable transit >/dev/null
vexec write -f transit/keys/oci-controlled-write type=rsa-2048 exportable=false >/dev/null
vexec write -f transit/keys/proof-sign type=ecdsa-p256 exportable=false >/dev/null
# the policy goes in on stdin: the token of the call is read from the first line of the same stream
docker exec -i -e VAULT_ADDR=https://127.0.0.1:8200 -e VAULT_CACERT=/certs/vault-ca.pem "$VAULT_NAME" sh -c 'read -r T; VAULT_TOKEN=$T vault policy write relay -' <<POLICY >/dev/null
$(cat "$RT/vault-root-token")
path "transit/sign/oci-controlled-write" { capabilities=["update"] }
path "transit/keys/oci-controlled-write" { capabilities=["read"] }
path "transit/sign/proof-sign" { capabilities=["update"] }
path "transit/sign/proof-sign/*" { capabilities=["update"] }
path "transit/keys/proof-sign" { capabilities=["read"] }
POLICY
vexec token create -policy=relay -no-default-policy -field=token > "$RT/vault-relay-token"
echo "vault up (TLS, https://vault:8200 on $DEMO_NET); keys oci-controlled-write (rsa-2048) and proof-sign (ecdsa-p256); tokens under $RT"
