#!/usr/bin/env bash
# The acceptance cycle on the running relay and one provider:
#   CONFORMANT -> external drift -> DRIFT -> separate Decision and Approval -> CIC UPDATE -> new observation -> CONFORMANT
# Every judgment is a chain the run recorded and the independent verifier accepted offline; the recovery starts only from a DRIFT chain
# that the verifier ACCEPTED (full_acceptance), and the update rests on a projection of the host's own read (the relay refuses any other).
# The drift is made OUTSIDE the relay, in the provider's world file. The update is the one write, and the provider's call log counts it.
#   recovery.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}; OUT=${2:?}; mkdir -p "$OUT"; : > "$OUT/known-chains"
j() { python3 -I -c "import sys,json; d=json.loads(sys.stdin.read().replace('RESULT ','',1)); print(eval(sys.argv[1]))" "$1"; }
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-initial.json"
"$HERE/env/drive.sh" "$REL" relay adopt-vcn > "$OUT/0-adopt.line"
echo "0 adopt: $(j "d['http'], d['answer'].get('state')" < "$OUT/0-adopt.line")"
observe() { # <n> <name>: one /set, verified offline; prints the verifier's answer line
  "$HERE/env/drive.sh" "$REL" relay set > "$OUT/$1-$2.line"
  python3 -I -c "
import json; d=json.loads(open('$OUT/$1-$2.line').read().replace('RESULT ','',1)); open('$OUT/$1-$2.response.json','w').write(json.dumps(d['answer'])); print('$1 $2: HTTP', d['http'])"
  "$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$1-$2" "$OUT/$1-$2.response.json" "$OUT/known-chains" | tee "$OUT/$1-$2.verdict"
}
observe 1 conformant
grep -q "verdict: \['CONFORMANT'\].*full_acceptance: ACCEPTED" "$OUT/1-conformant.verdict" || { echo "STOP: the first observation is not a fully accepted CONFORMANT"; exit 1; }
python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['vcns'][0]['freeformTags']['env']='dev'; json.dump(w,open(p,'w'))"
echo "-- external drift made at the provider (env tag prod -> dev)"
observe 2 drift
# the gate of the recovery: only a DRIFT the verifier accepted in full may start one
grep -q "verdict: \['DRIFT'\].*full_acceptance: ACCEPTED" "$OUT/2-drift.verdict" || { echo "STOP: no recovery from evidence the verifier does not accept"; exit 1; }
SNAP_BEFORE=$("$HERE/env/snapshot.sh" relay)
CIC_DEMO_TAG=env CIC_DEMO_TAG_TO=prod "$HERE/env/drive.sh" "$REL" relay recover-vcn > "$OUT/3-recover.line"
echo "3 recover (CIC UPDATE): $(j "d['http'], d['answer'].get('state'), d['answer'].get('record',{}).get('if_match')" < "$OUT/3-recover.line")"
SNAP_AFTER=$("$HERE/env/snapshot.sh" relay)
echo "   before: $SNAP_BEFORE"; echo "   after:  $SNAP_AFTER"
AD=$(j "d['answer']['record']['approval_digest']" < "$OUT/3-recover.line")
CIC_DEMO_APPROVAL=$AD "$HERE/env/drive.sh" "$REL" relay evidence-update-vcn > "$OUT/4-update-evidence.line"
echo "4 update evidence package: $(j "d['http'], d['answer'].get('package',{}).get('written'), d['answer'].get('error',{}).get('code','')" < "$OUT/4-update-evidence.line")"
# the update package, offline: the independent verifier of the package (no network, no Vault, no relay code)
observe 5 conformant-after-update
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
docker exec cic-demo-relay tar -C /run-demo -cf - state | tar -x -C "$OUT"
PKG=$(basename "$(ls -d "$OUT"/state/packages/update-[0-9a-f]* | grep -v update-attempt | head -1)")
# the verifier is built from the pinned tree of THIS run (PINS_FILE), not from a default tree: a tree older than the policy cannot read it
eval "RELAY_TREE=$RELAY_TREE"
docker run --rm --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e CGO_ENABLED=0 -e GOPROXY=off -e GOCACHE=/gc \
  -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gomod:/go/pkg/mod:ro" -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gocache:/gc" -v "$RELAY_TREE:/src:ro" -v "$OUT:/r:ro" -v "$RT/rel/$REL:/rel:ro" -w /src "$GO_IMAGE" \
  go run ./cmd/m5verify --kind update --package "/r/state/packages/$PKG" --policy /rel/config/package-policy.json | python3 -I -c "import sys,json; d=json.load(sys.stdin); print('update package offline: accepted =', d['accepted'])"
python3 -I -B "$HERE/measure/recovery-link-verify.py" "$OUT" 2-drift x 5-conformant-after-update
echo "provider writes: $(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true) ($(grep -v '"method": "GET"' "$OUT/provider-calls.jsonl" | tr -d '\n'))"
