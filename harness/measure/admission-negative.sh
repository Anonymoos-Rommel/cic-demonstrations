#!/usr/bin/env bash
# The negative measurement of the relay's own admission: a modified module, a bad profile, a foreign signer and a different realization
# are each presented to the running relay binary (prod trust mode) and must be refused by it. A variant counts only if the relay logs
# the refusal AND does not log "Module admitted". The good release is measured first, as the control: it must be admitted.
#   admission-negative.sh   (needs net-up/vault-up and a release named "good" and one named "foreign" from release.sh)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
GOOD=$RT/rel/good; FOREIGN=$RT/rel/foreign
[ -d "$GOOD" ] && [ -d "$FOREIGN" ] || { echo "release.sh good and release.sh foreign first" >&2; exit 2; }
RESULT=$HERE/measure/admission-negative.result.tsv
: > "$RESULT"
mk() { rm -rf "$RT/rel/$1"; cp -r "$GOOD" "$RT/rel/$1"; }
flip() { python3 -I - "$1" <<'PY'
import sys
b = bytearray(open(sys.argv[1], "rb").read()); b[len(b) // 2] ^= 1; open(sys.argv[1], "wb").write(b)
PY
}
run() { # <name> <expect-regex>
  local name=$1 expect=$2 log verdict
  "$HERE/env/relay-up.sh" "$name" "m-$name" >/dev/null 2>&1 || true
  sleep 1
  log=$(relay_log "cic-demo-m-$name")
  local admitted=0; grep -q '"msg":"Module admitted."' <<<"$log" && admitted=1
  local code; code=$(grep -oE "$expect" <<<"$log" | head -1 || true)
  if [ "$name" = control ]; then
    [ $admitted = 1 ] && verdict=PASS || verdict=FAIL
  else
    [ $admitted = 0 ] && [ -n "$code" ] && verdict=PASS || verdict=FAIL
  fi
  local state; state=$(docker inspect -f '{{.State.Status}}' "cic-demo-m-$name" 2>/dev/null || echo gone)
  local line; line=$(grep -E "$expect" <<<"$log" | head -1 | cut -c1-260 || true)
  printf '%s\t%s\tadmitted=%s\trelay=%s\trefusal=%s\n' "$name" "$verdict" "$admitted" "$state" "${code:-none}" | tee -a "$RESULT"
  [ -z "$line" ] || printf '    log: %s\n' "$line" >> "$RESULT"
  docker rm -f "cic-demo-m-$name" >/dev/null 2>&1 || true
}
cp -r "$GOOD" "$RT/rel/control"
run control 'Module admitted'
mk tampered-module;           flip "$RT/rel/tampered-module/components/oracle-cloud.wasm"
mk tampered-module-manifest;  W=$RT/rel/tampered-module-manifest/components; flip "$W/oracle-cloud.wasm"
  python3 -I - "$W" <<'PY'
import hashlib, sys, re, pathlib
d = pathlib.Path(sys.argv[1]); w = (d / "oracle-cloud.wasm").read_bytes(); y = d / "oracle-cloud.yaml"
s = re.sub(r"wasmDigest: \S+", "wasmDigest: " + hashlib.sha256(w).hexdigest(), y.read_text()); y.write_text(s)
PY
mk bad-profile;               flip "$RT/rel/bad-profile/components/oracle-cloud.abi-profile.json"
mk foreign-signer
  for f in oracle-cloud.envelope.json oracle-cloud.envelope.sig oracle-cloud.pem; do ls "$FOREIGN/components" | grep -qx "$f" && cp "$FOREIGN/components/$f" "$RT/rel/foreign-signer/components/$f"; done
mk other-realization;         flip "$RT/rel/other-realization/operator/realization.json"
for v in tampered-module tampered-module-manifest bad-profile foreign-signer other-realization; do
  case $v in
    tampered-module) e='WASM digest mismatch|WASM_DIGEST_MISMATCH' ;;
    tampered-module-manifest) e='WASM_DIGEST_MISMATCH|EXECUTED_DIGEST_MISMATCH|SIGNATURE_INVALID' ;;
    bad-profile) e='PROFILE_[A-Z_]+|profile[^"]*(digest|signature)[^"]*' ;;
    foreign-signer) e='PKI verification failed|certificate verification failed|SIGNER_NOT_AUTHORIZED|KEY_MISMATCH|SIGNATURE_INVALID' ;;
    other-realization) e='realization[^"]*' ;;
  esac
  run "$v" "$e"
done
echo "result: $RESULT"
