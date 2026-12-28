#!/usr/bin/env bash
# The negative measurement of the write path of the running relay, at the adoption of the VCN: an Approval that has expired, an Approval
# signed by a key that holds only the writer role, an Approval that claims the approver's id but is signed by another key, and a request to
# a relay whose module admission was refused. After each refusal the ledger and the provider's WRITE calls must be unchanged; the one
# read the observation makes is allowed (and counted). The control, the same step with a valid Approval, runs last and must be accepted.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
GOOD=${1:-good}; FOREIGN=${2:-foreign}
RESULT=$HERE/measure/adoption-negative.result.tsv; : > "$RESULT"
"$HERE/env/stub-up.sh" "$GOOD" "$HERE/provider-sim/world-initial.json" >/dev/null
step() { # <release> <suffix> <step> <expected-reads> <expect: refused|accepted>
  local rel=$1 suf=$2 s=$3 reads=$4 expect=$5 before after out code verdict
  before=$("$HERE/env/snapshot.sh" "$suf")
  out=$("$HERE/env/drive.sh" "$rel" "$suf" "$s" || true)
  after=$("$HERE/env/snapshot.sh" "$suf")
  code=$(python3 -I -c 'import sys,json; l=sys.stdin.read().strip().replace("RESULT ","",1); d=json.loads(l) if l else {}; print(d.get("http","none"), (d.get("answer") or {}).get("error",{}).get("code","") if isinstance((d.get("answer") or {}).get("error"),dict) else (d.get("answer") or {}).get("code",""))' <<<"$out")
  local rb=${before##*provider_reads=}; local ra=${after##*provider_reads=}
  local lb=${before%% *} la=${after%% *} wb=${before##*provider_writes=} wa=${after##*provider_writes=}
  rb=${rb%% *}; ra=${ra%% *}
  if [ "$expect" = refused ]; then
    [ "$lb" = "$la" ] && [ "$wb" = "$wa" ] && [ $((ra - rb)) -eq "$reads" ] && [[ "$code" != 200* ]] && verdict=PASS || verdict=FAIL
  else
    [[ "$code" == 200* ]] && [ "$wb" = "$wa" ] && verdict=PASS || verdict=FAIL
  fi
  printf '%s\t%s\t%s\thttp/code=%s\tledger %s->%s\treads +%s\twrites %s->%s\n' "$s" "$suf" "$verdict" "$code" "${lb#ledger=}" "${la#ledger=}" "$((ra - rb))" "$wb" "$wa" | tee -a "$RESULT"
}
"$HERE/env/relay-up.sh" "$GOOD" relay >/dev/null 2>&1
step "$GOOD" relay adopt-vcn-expired-approval 1 refused
step "$GOOD" relay adopt-vcn-expired-in-window 1 refused
step "$GOOD" relay adopt-vcn-writer-signs 1 refused
step "$GOOD" relay adopt-vcn-forged-approver 1 refused
# a relay whose module was refused at admission: the same release with a modified module
rm -rf "${RT:?}/rel/unadmitted"; cp -r "$RT/rel/$GOOD" "$RT/rel/unadmitted"
python3 -I - "$RT/rel/unadmitted/components/oracle-cloud.wasm" <<'PY'
import sys
b = bytearray(open(sys.argv[1], "rb").read()); b[len(b) // 2] ^= 1; open(sys.argv[1], "wb").write(b)
PY
"$HERE/env/relay-up.sh" unadmitted unadmitted >/dev/null 2>&1
step unadmitted unadmitted adopt-vcn 0 refused
docker rm -f cic-demo-unadmitted >/dev/null 2>&1 || true
# a profile signed by a key that holds no profile:sign authority in the run's trust bundle (the foreign release's profile signer)
rm -rf "${RT:?}/rel/foreign-profile"; cp -r "$RT/rel/$GOOD" "$RT/rel/foreign-profile"
for f in oracle-cloud.abi-profile.sig oracle-cloud.abi-profile.spki; do cp "$RT/rel/$FOREIGN/components/$f" "$RT/rel/foreign-profile/components/$f"; done
"$HERE/env/relay-up.sh" foreign-profile foreignprofile >/dev/null 2>&1
step foreign-profile foreignprofile adopt-vcn 0 refused
docker rm -f cic-demo-foreignprofile >/dev/null 2>&1 || true
step "$GOOD" relay adopt-vcn 1 accepted
echo "result: $RESULT"
