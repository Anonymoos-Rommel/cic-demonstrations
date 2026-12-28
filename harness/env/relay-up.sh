#!/usr/bin/env bash
# Starts the relay binary in prod trust mode on the isolated network, from a release directory written by release.sh. The configuration
# is streamed in and held in memory (tmpfs); the Vault token and the API token are handed over in a stream, never in a docker
# environment or an image. The relay's own admission decides whether the module, the profile and the realization are admitted.
#   relay-up.sh <release-name> [container-suffix]
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
REL=$RT/rel/${1:?the release name}; SUF=${2:-relay}
eval "ENGINE_BIN=$ENGINE_BIN"
NAME=cic-demo-$SUF
[ -f "$REL/relay.env" ] || { echo "no release $REL" >&2; exit 2; }
docker rm -f "$NAME" >/dev/null 2>&1 || true
T="rw,mode=0700,uid=$(id -u),gid=$(id -g)"
docker run -d --name "$NAME" --network "$DEMO_NET" --log-driver json-file --ulimit core=0 --read-only -u "$(id -u):$(id -g)" \
  -e HTTP_PROXY= -e HTTPS_PROXY= -e http_proxy= -e https_proxy= --add-host "$PROVIDER_HOST:$PROVIDER_IP" \
  --tmpfs "/run-demo:$T" --tmpfs /etc/cic-relay/components.d:"$T" --tmpfs "/operator:$T" --tmpfs "/pki:$T" --tmpfs "/runtime:$T" --tmpfs "/demo:$T" --tmpfs "/secret:$T" --tmpfs "/tmp:$T" -v "$ENGINE_BIN:/engine:ro" \
  -v "$RT/bin:/bin-demo:ro" -w /run-demo -e HOME=/tmp "$GO_IMAGE" \
  sh -c 'umask 077; mkdir -p state trace audit; while [ ! -f /secret/go ]; do sleep 0.2; done; set -a; . /secret/env; set +a; /bin-demo/relay >/run-demo/relay.log 2>&1; rc=$?; cat /run-demo/relay.log; exit $rc' >/dev/null
push() { tar -C "$1" -cf - . | docker exec -i "$NAME" tar -C "$2" --no-same-owner --no-overwrite-dir -xf -; }
push "$REL/components" /etc/cic-relay/components.d
push "$REL/operator" /operator
push "$REL/pki" /pki
tar -C "$REL/runtime" -cf - approver-keys.json bundle.json log.key | docker exec -i "$NAME" tar -C /runtime --no-same-owner -xf -
mkdir -p "$RT/stage-$SUF"; rm -rf "$RT/stage-$SUF/config"; mkdir -p "$RT/stage-$SUF/config"; cp -r "$REL/config/." "$RT/stage-$SUF/config/"
tar -C "$RT/stage-$SUF" -cf - config | docker exec -i "$NAME" tar -C /demo --no-same-owner -xf -
rm -rf "$RT/stage-$SUF"
docker exec -i "$NAME" sh -c 'cat >/pki/vault-ca.pem' < "$RT/vault-ca.pem"
docker exec -i "$NAME" sh -c 'cat >/pki/stub-ca.pem' < "$REL/stub/ca.pem"
APITOKEN=$(openssl rand -hex 24)
{
  cat "$REL/relay.env"
  printf 'VAULT_ADDR=https://vault:8200\nVAULT_TOKEN=%s\nVAULT_CACERT=/pki/vault-ca.pem\nCIC_VAULT_MOUNT=transit\nCIC_VAULT_KEY=proof-sign\nSSL_CERT_FILE=/pki/stub-ca.pem\n' "$(cat "$RT/vault-relay-token")"
  printf 'CIC_TRACE_V2_DIR=/run-demo/trace\nCIC_AUDIT_REPO_PATH=/run-demo/audit\nCIC_API_TOKEN=%s\nCIC_API_PRINCIPAL_ID=demo-1\nCIC_API_PRINCIPAL_TYPE=service\n' "$APITOKEN"
} | docker exec -i "$NAME" sh -c 'cat >/secret/env'
printf 'Authorization: Bearer %s\n' "$APITOKEN" | docker exec -i "$NAME" sh -c 'cat >/secret/auth && touch /secret/go'
echo "$APITOKEN" > "$RT/api-token-$SUF"
for _ in $(seq 1 40); do
  docker exec "$NAME" sh -c 'test -s /run-demo/relay.log' 2>/dev/null && break; sleep 0.5
done
sleep 3
docker exec "$NAME" sh -c 'grep -E "\"level\":\"(fatal|error)\"|admitted|Module" /run-demo/relay.log | cut -c1-400 | tail -12' || true
