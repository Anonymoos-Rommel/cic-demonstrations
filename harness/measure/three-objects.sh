#!/usr/bin/env bash
# The whole scenario of the three objects on ONE running relay and ONE provider, from adoption to the recovered state:
#   adopt VCN, subnet, instance -> observe all three -> drift made OUTSIDE the relay in all three -> observe all three (DRIFT)
#   -> one authorised recovery per object (its own Decision, its own Approval, one provider write each) -> observe all three again
# Every judgment is a chain the relay recorded and the independent verifier accepted offline (full_acceptance); the update packages are
# checked offline, too. The script only sequences the driver's steps and reads their RESULT lines; the relay and the verifier decide.
# SYNTHETIC SCOPE (the instance): the provider simulation's units, CPU ratio, boot volume and attachments are the demonstration's own model;
# spot and the network interfaces of the original schema stay named gaps, so the instance's best verdict is INCOMPLETE, never CONFORMANT.
#   three-objects.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
eval "RELAY_TREE=$RELAY_TREE"
REL=${1:?release}; OUT=${2:?outdir}; mkdir -p "$OUT"; : > "$OUT/known-chains"; : > "$OUT/summary.tsv"
SC=ocid1.compartment.oc1..demoscope0001
VCN=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001; SUB=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001; INS=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001
d() { "$HERE/env/drive.sh" "$REL" relay "$@"; }
line_field() { python3 -I -c "import sys,json; d=json.loads(sys.stdin.read().replace('RESULT ','',1)); print(eval(sys.argv[1]))" "$1"; }
row() { printf '%s\t%s\n' "$1" "$2" | tee -a "$OUT/summary.tsv"; }
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-three.json"
d adopt-vcn > "$OUT/0-adopt-vcn.line"
CIC_DEMO_RESOURCE=$SUB d adopt:subnet > "$OUT/0-adopt-subnet.line"
CIC_DEMO_RESOURCE=$INS CIC_DEMO_EXPECT="cic-ref:$SC:prod-subnet" d adopt:instance > "$OUT/0-adopt-instance.line"
row "adopt" "vcn HTTP $(line_field "d['http']" < "$OUT/0-adopt-vcn.line"), subnet HTTP $(line_field "d['http']" < "$OUT/0-adopt-subnet.line"), instance HTTP $(line_field "d['http']" < "$OUT/0-adopt-instance.line")"
observe() { # <phase> <kind>: one /set of the kind's request, verified offline; the row is the verdict object and the verifier's answer
  local ph=$1 k=$2 req=""
  [ "$k" = vcn ] && req="" || req="$RT/rel/$REL/request-$k.json"
  d set $req > "$OUT/$ph-$k.line"
  local v; v=$(python3 -I "$HERE/measure/verdict.py" "$OUT/$ph-$k.line" "$OUT/$ph-$k.response.json")
  local kind_arg=""; [ "$k" = vcn ] || kind_arg=$k
  local a; a=$("$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$ph-$k" "$OUT/$ph-$k.response.json" "$OUT/known-chains" $kind_arg 2>&1 | tail -1 | sed 's/^chain [0-9a-f]* | //')
  row "$ph $k" "$v | $a"
}
for k in vcn subnet instance; do observe 1-observe "$k"; done
python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p))
for kind in ('vcns','subnets','instances'): w[kind][0]['freeformTags']['env']='dev'
json.dump(w,open(p,'w'))"
row "drift" "the env tag of all three set to dev at the provider, outside the relay"
for k in vcn subnet instance; do observe 2-drift "$k"; done
SNAP0=$("$HERE/env/snapshot.sh" relay)
CIC_DEMO_TAG=env CIC_DEMO_TAG_TO=prod d recover-vcn > "$OUT/3-recover-vcn.line"
CIC_DEMO_RESOURCE=$SUB CIC_DEMO_TAG=env CIC_DEMO_TAG_TO=prod d recover:subnet > "$OUT/3-recover-subnet.line"
CIC_DEMO_RESOURCE=$INS CIC_DEMO_TAG=env CIC_DEMO_TAG_TO=prod d recover:instance > "$OUT/3-recover-instance.line"
for k in vcn subnet instance; do row "recover $k" "$(line_field "d['http'], d['answer'].get('state')" < "$OUT/3-recover-$k.line")"; done
SNAP1=$("$HERE/env/snapshot.sh" relay)
row "provider writes" "before: $SNAP0 | after: $SNAP1"
CIC_DEMO_APPROVAL=$(line_field "d['answer']['record']['approval_digest']" < "$OUT/3-recover-vcn.line") d evidence-update-vcn > "$OUT/4-evidence-vcn.line"
for k in subnet instance; do
  CIC_DEMO_RESOURCE=$([ $k = subnet ] && echo $SUB || echo $INS) CIC_DEMO_APPROVAL=$(line_field "d['answer']['record']['approval_digest']" < "$OUT/3-recover-$k.line") d "evidence-update:$k" > "$OUT/4-evidence-$k.line"
done
row "update evidence" "vcn HTTP $(line_field "d['http']" < "$OUT/4-evidence-vcn.line"), subnet HTTP $(line_field "d['http']" < "$OUT/4-evidence-subnet.line"), instance HTTP $(line_field "d['http']" < "$OUT/4-evidence-instance.line")"
for k in vcn subnet instance; do observe 5-recovered "$k"; done
# the update packages, offline, each under the policy of its kind
docker exec cic-demo-relay tar -C /run-demo -cf - state | tar -x -C "$OUT"
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
for dir in "$OUT"/state/packages/update-[0-9a-f]*; do
  [ -f "$dir/manifest.json" ] || continue
  for pol in package-policy.json subnet-package-policy.json instance-package-policy.json; do
    if "$RT/bin/m5verify" --kind update --package "$dir" --policy "$RT/rel/$REL/config/$pol" >/dev/null 2>&1; then row "update package offline" "$(basename "$dir" | cut -c1-24) accepted under $pol"; break; fi
  done
done
row "provider writes in total" "$(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true): $(grep -v '"method": "GET"' "$OUT/provider-calls.jsonl" | python3 -I -c "
import sys,json; print(', '.join(json.loads(l)['method']+' '+json.loads(l)['path'].rsplit('/',1)[-1][:34] for l in sys.stdin))")"
bad=$(grep -c "NOT_ACCEPTED\|NOT_EVALUATED" "$OUT/summary.tsv" || true)
row "aggregate" "chains with a full_acceptance other than ACCEPTED: $bad"
