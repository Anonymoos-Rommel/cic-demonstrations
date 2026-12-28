#!/usr/bin/env bash
# The three relation states of the instance to its subnet, on one running relay and one provider, with TWO adopted subnets of the same
# realization (prod-subnet and prod-subnet-b). The instance is adopted with the signed expectation "its subnet is prod-subnet"; the provider's
# VNIC attachment (changed OUTSIDE the relay) then names:
#   1. the expected subnet          -> RELATION_CONFORMANT
#   2. the other adopted subnet     -> RELATION_DRIFT
#   3. a subnet nothing holds       -> RELATION_NOT_VERIFIED
# Per case the row keeps three things apart: the instance's own verdict object (the local judgment of the object), the relation claim of the
# verifier (the relation judgment), and the full acceptance (which must refuse a relation that is not the expected one).
# SYNTHETIC RELATION CONTROL: it says nothing about the real OCI instance or its migratability.
#   relation-controls.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?release}; OUT=${2:?outdir}; mkdir -p "$OUT"; : > "$OUT/known-chains"; RESULT=$OUT/result.tsv; : > "$RESULT"
SC=ocid1.compartment.oc1..demoscope0001; INS=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001
SUBA=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001; SUBB=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000002
start() {
  "$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-four.json" >/dev/null 2>&1; sleep 3
  CIC_DEMO_RESOURCE=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001 "$HERE/env/drive.sh" "$REL" relay adopt:vcn >/dev/null
  CIC_DEMO_RESOURCE=$SUBA "$HERE/env/drive.sh" "$REL" relay adopt:subnet >/dev/null
  CIC_DEMO_RESOURCE=$SUBB CIC_DEMO_NAME=prod-subnet-b "$HERE/env/drive.sh" "$REL" relay adopt:subnet >/dev/null
  CIC_DEMO_RESOURCE=$INS CIC_DEMO_EXPECT="cic-ref:$SC:prod-subnet" "$HERE/env/drive.sh" "$REL" relay adopt:instance >/dev/null
}
run() { # <name> <subnet the attachment names> <expected relation verdict> <expect full acceptance yes|no>
  local name=$1 att=$2 want=$3 fa=$4
  start
  python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['attachments'][0]['subnetId']='$att'; json.dump(w,open(p,'w'))"
  "$HERE/env/drive.sh" "$REL" relay set "$RT/rel/$REL/request-instance.json" > "$OUT/$name.line"
  local v; v=$(python3 -I "$HERE/measure/verdict.py" "$OUT/$name.line" "$OUT/$name.json")
  "$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$name" "$OUT/$name.json" "$OUT/known-chains" instance > "$OUT/$name.verify" 2>&1 || true
  local rel full
  rel=$(python3 -I -c "
import json; r=json.load(open('$OUT/$name/verification.json'))['result']
c=[x for x in r['claims'] if x['id']=='relation_conformance'][0]
print(c['status'], '|', (c.get('basis') or [c.get('reason','')])[0][:150])")
  full=$(python3 -I -c "import json; print(json.load(open('$OUT/$name/verification.json'))['result']['full_acceptance'])")
  local res=FAIL ok=no
  if [ "$fa" = yes ] && [ "$full" = ACCEPTED ]; then ok=yes; fi
  if [ "$fa" = no ] && [ "$full" != ACCEPTED ]; then ok=yes; fi
  if echo "$rel" | grep -q "$want" && [ "$ok" = yes ]; then res=PASS; fi
  printf '%s\t%s\tinstance verdict: %s\trelation claim: %s\tfull_acceptance: %s\n' "$name" "$res" "$v" "$rel" "$full" | tee -a "$RESULT"
}
run expected-subnet          "$SUBA" RELATION_CONFORMANT    yes
run other-adopted-subnet     "$SUBB" RELATION_DRIFT         no
run subnet-nothing-holds     ocid1.subnet.oc1.eu-frankfurt-1.otherxxxxxxxx RELATION_NOT_VERIFIED no
echo "PASS $(grep -c PASS "$RESULT") of $(wc -l < "$RESULT")"
