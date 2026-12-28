#!/usr/bin/env bash
# Variants of the provider's world for the subnet and the instance, each on a fresh relay and world after the adoption of the three objects,
# changed OUTSIDE the relay, then the object observed and the chain verified offline. The row says what the answer's verdict object is and
# whether the verifier accepts the chain in full. PASS = the variant is NOT shown as a conformant object (DRIFT, or INCOMPLETE/refused), or
# the verifier does not accept the chain in full; the controls end as the kind's best verdict, fully accepted.
# SYNTHETIC SCOPE (the instance): its contract is the demonstration's own.
#   kind-negative.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?release}; OUT=${2:?outdir}; mkdir -p "$OUT"; : > "$OUT/known-chains"; RESULT=$OUT/result.tsv; : > "$RESULT"
SC=ocid1.compartment.oc1..demoscope0001; INS=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001
start() {
  "$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-three.json" >/dev/null 2>&1; sleep 3
  CIC_DEMO_RESOURCE=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001 "$HERE/env/drive.sh" "$REL" relay adopt:vcn >/dev/null
  CIC_DEMO_RESOURCE=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001 "$HERE/env/drive.sh" "$REL" relay adopt:subnet >/dev/null
  CIC_DEMO_RESOURCE=$INS CIC_DEMO_EXPECT="cic-ref:$SC:prod-subnet" "$HERE/env/drive.sh" "$REL" relay adopt:instance >/dev/null
}
run() { # <name> <kind> <best verdict> <python over w, s (subnet), i (instance), a (vnic attachment)> <expect: not-best|best>
  local name=$1 kind=$2 best=$3 expect=$5
  start; [ -z "$4" ] || python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); s=w['subnets'][0]; i=w['instances'][0]; a=w['attachments'][0]; $4; json.dump(w,open(p,'w'))"
  "$HERE/env/drive.sh" "$REL" relay set "$RT/rel/$REL/request-$kind.json" > "$OUT/$name.line"
  local v; v=$(python3 -I "$HERE/measure/verdict.py" "$OUT/$name.line" "$OUT/$name.json")
  local http; http=$(echo "$v" | sed -n 's/^HTTP \([0-9]*\).*/\1/p'); local acc="no-chain" full=no
  if [ "$http" = 200 ]; then
    acc=$("$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$name" "$OUT/$name.json" "$OUT/known-chains" "$kind" 2>&1 | tail -1)
    echo "$acc" | grep -q "full_acceptance: ACCEPTED" && full=yes
  fi
  local isbest=no; echo "$v" | grep -q "$best" && [ "$full" = yes ] && isbest=yes
  local res=FAIL
  if [ "$expect" = best ] && [ "$isbest" = yes ]; then res=PASS; fi
  if [ "$expect" = not-best ] && [ "$isbest" = no ]; then res=PASS; fi
  printf '%s\t%s\t%s\t%s\tfull_acceptance=%s\n' "$name" "$res" "$kind" "$v" "$full" | tee -a "$RESULT"
}
run subnet-control                  subnet CONFORMANT ""                                                                 best
run subnet-cidr-changed             subnet CONFORMANT "s['cidrBlock']='10.0.2.0/24'"                                    not-best
run subnet-public-access-flipped    subnet CONFORMANT "s['prohibitPublicIpOnVnic']=False"                               not-best
run subnet-tag-changed              subnet CONFORMANT "s['freeformTags']['env']='dev'"                                  not-best
run subnet-extra-tag                subnet CONFORMANT "s['freeformTags']['extra']='x'"                                  not-best
run subnet-defined-tag-present      subnet CONFORMANT "s['definedTags']={'ns':{'k':'v'}}"                               not-best
run subnet-other-parent             subnet CONFORMANT "s['vcnId']='ocid1.vcn.oc1.eu-frankfurt-1.otherxxxxxxxx'"         not-best
run subnet-parent-missing           subnet CONFORMANT "del s['vcnId']"                                                  not-best
run instance-control                instance INCOMPLETE ""                                                              best
run instance-memory-changed         instance INCOMPLETE "i['shapeConfig']['memoryInGBs']=32"                            not-best
run instance-cpu-changed            instance INCOMPLETE "i['shapeConfig']['ocpus']=4"                                   not-best
run instance-cpu-reported-as-float  instance INCOMPLETE "i['shapeConfig']['ocpus']=2.0"                                 not-best
run instance-image-changed          instance INCOMPLETE "i['sourceDetails']['imageId']='ocid1.image.oc1.eu-frankfurt-1.otherimage'" not-best
run instance-zone-changed           instance INCOMPLETE "i['availabilityDomain']='AD-2'"                                not-best
run instance-defined-tag-present    instance INCOMPLETE "i['definedTags']={'ns':{'k':'v'}}"                             not-best
run instance-subnet-relation-other  instance INCOMPLETE "a['subnetId']='ocid1.subnet.oc1.eu-frankfurt-1.otherxxxxxxxx'" not-best
run instance-no-vnic-attachment     instance INCOMPLETE "w['attachments']=[]"                                           not-best
echo "PASS $(grep -c 'PASS' "$RESULT") of $(wc -l < "$RESULT")"
