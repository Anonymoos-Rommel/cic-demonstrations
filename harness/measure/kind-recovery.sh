#!/usr/bin/env bash
# The acceptance cycle of one kind (subnet) on the running relay and one provider, from the semantic release of that kind:
#   adopted object -> CONFORMANT -> external drift -> DRIFT -> separate Decision and Approval -> CIC UPDATE -> new observation -> CONFORMANT
# Every judgment is a chain the run recorded and the independent verifier accepted offline (full_acceptance); the recovery starts only from a
# DRIFT chain that the verifier ACCEPTED, and the update rests on the host's own read of the object (the relay refuses any other).
# The drift is made OUTSIDE the relay, in the provider's world file. The update is the one write, and the provider's call log counts it.
# The script only sequences the driver's steps and reads their RESULT lines; the relay and the verifier decide.
#   kind-recovery.sh <release> <kind> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?release}; KIND=${2:?kind}; OUT=${3:?outdir}; mkdir -p "$OUT"; : > "$OUT/known-chains"
j() { python3 -I -c "import sys,json; d=json.loads(sys.stdin.read().replace('RESULT ','',1)); print(eval(sys.argv[1]))" "$1"; }
case "$KIND" in
  subnet) RES=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001; WORLD=subnets; GOOD=CONFORMANT; EXPECT="" ;;
  # the instance's synthetic contract leaves two fields unprovable (spot and the network interfaces are named gaps), so its best verdict is
  # INCOMPLETE, never CONFORMANT; "recovered" there means the drift is gone and the evidence is fully accepted
  instance) RES=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001; WORLD=instances; GOOD=INCOMPLETE; EXPECT="cic-ref:ocid1.compartment.oc1..demoscope0001:prod-subnet" ;;
  *) echo "unknown kind $KIND" >&2; exit 2 ;;
esac
VCN=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001
REQ=$RT/rel/$REL/request-$KIND.json
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-three.json"
CIC_DEMO_RESOURCE=$VCN "$HERE/env/drive.sh" "$REL" relay adopt:vcn > "$OUT/0-adopt-vcn.line"
if [ "$KIND" = instance ]; then
  CIC_DEMO_RESOURCE=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001 "$HERE/env/drive.sh" "$REL" relay adopt:subnet > "$OUT/0-adopt-subnet.line"
fi
CIC_DEMO_RESOURCE=$RES CIC_DEMO_EXPECT=$EXPECT "$HERE/env/drive.sh" "$REL" relay "adopt:$KIND" > "$OUT/0-adopt-$KIND.line"
echo "0 adopt vcn: HTTP $(j "d['http']" < "$OUT/0-adopt-vcn.line"), adopt $KIND: HTTP $(j "d['http']" < "$OUT/0-adopt-$KIND.line")"
observe() { # <n> <name>: one /set of the kind's request, verified offline; prints the verifier's answer line
  "$HERE/env/drive.sh" "$REL" relay set "$REQ" > "$OUT/$1-$2.line"
  echo "$1 $2: $(python3 -I "$HERE/measure/verdict.py" "$OUT/$1-$2.line" "$OUT/$1-$2.response.json")"
  "$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$1-$2" "$OUT/$1-$2.response.json" "$OUT/known-chains" "$KIND" | tee "$OUT/$1-$2.verdict"
}
observe 1 conformant
good() { grep -q "full_acceptance: ACCEPTED" "$OUT/$1.verdict" && grep -q "verdict_object\": \"$GOOD" "$OUT/$1.response.json"; }
good 1-conformant || { echo "STOP: the first observation is not a fully accepted $GOOD"; exit 1; }
python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['$WORLD'][0]['freeformTags']['env']='dev'; json.dump(w,open(p,'w'))"
echo "-- external drift made at the provider (env tag prod -> dev)"
observe 2 drift
grep -q "verdict: \['DRIFT'\].*full_acceptance: ACCEPTED" "$OUT/2-drift.verdict" || { echo "STOP: no recovery from evidence the verifier does not accept"; exit 1; }
SNAP_BEFORE=$("$HERE/env/snapshot.sh" relay)
CIC_DEMO_RESOURCE=$RES CIC_DEMO_TAG=env CIC_DEMO_TAG_TO=prod "$HERE/env/drive.sh" "$REL" relay "recover:$KIND" > "$OUT/3-recover.line"
echo "3 recover (CIC UPDATE): $(j "d['http'], d['answer'].get('state'), d['answer'].get('record',{}).get('if_match')" < "$OUT/3-recover.line")"
SNAP_AFTER=$("$HERE/env/snapshot.sh" relay)
echo "   before: $SNAP_BEFORE"; echo "   after:  $SNAP_AFTER"
AD=$(j "d['answer']['record']['approval_digest']" < "$OUT/3-recover.line")
CIC_DEMO_RESOURCE=$RES CIC_DEMO_APPROVAL=$AD "$HERE/env/drive.sh" "$REL" relay "evidence-update:$KIND" > "$OUT/4-update-evidence.line"
echo "4 update evidence package: $(j "d['http'], d['answer'].get('package',{}).get('written'), d['answer'].get('error',{}).get('code','')" < "$OUT/4-update-evidence.line")"
observe 5 conformant-after-update
good 5-conformant-after-update && echo "recovered: $GOOD again, fully accepted" || echo "NOT recovered"
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
docker exec cic-demo-relay tar -C /run-demo -cf - state | tar -x -C "$OUT"
PKG=$(basename "$(ls -d "$OUT"/state/packages/update-[0-9a-f]* | grep -v update-attempt | head -1)")
eval "RELAY_TREE=$RELAY_TREE"
POLICY=package-policy.json; [ "$KIND" = vcn ] || POLICY=$KIND-package-policy.json
docker run --rm --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e CGO_ENABLED=0 -e GOPROXY=off -e GOCACHE=/gc \
  -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gomod:/go/pkg/mod:ro" -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gocache:/gc" -v "$RELAY_TREE:/src:ro" -v "$OUT:/r:ro" -v "$RT/rel/$REL:/rel:ro" -w /src "$GO_IMAGE" \
  go run ./cmd/m5verify --kind update --package "/r/state/packages/$PKG" --policy "/rel/config/$POLICY" | python3 -I -c "import sys,json; d=json.load(sys.stdin); print('update package offline: accepted =', d['accepted'])"
echo "provider writes: $(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true) ($(grep -v '"method": "GET"' "$OUT/provider-calls.jsonl" | tr -d '\n'))"
