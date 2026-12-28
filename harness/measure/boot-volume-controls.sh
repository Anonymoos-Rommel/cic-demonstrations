#!/usr/bin/env bash
# Live controls of the boot volume companion observation on the running relay and the provider simulation: one positive control and the
# negative ones. For each case the world is changed OUTSIDE the relay, the instance is observed, and the answer is read: whether the host
# sent the boot volume read (counted in the provider's own log), whether the answer carries a boot volume size, the verdict, and whether the
# independent verifier accepts the chain.
# SYNTHETIC SCOPE: the simulation's attachment list and volume are the demonstration's own model; they say nothing about the real OCI service.
#   boot-volume-controls.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?release}; OUT=${2:?outdir}
T=${TMPDIR:-/tmp}
SC=ocid1.compartment.oc1..demoscope0001
INS=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001
VOL=ocid1.bootvolume.oc1.eu-frankfurt-1.demoboot000000001
mkdir -p "$OUT"; : > "$OUT/known-chains"
start() { # fresh world with the three objects adopted
  "$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-three.json" >/dev/null 2>&1; sleep 3
  CIC_DEMO_RESOURCE=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001 "$HERE/env/drive.sh" "$REL" relay adopt:vcn >/dev/null
  CIC_DEMO_RESOURCE=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001 "$HERE/env/drive.sh" "$REL" relay adopt:subnet >/dev/null
  CIC_DEMO_RESOURCE=$INS CIC_DEMO_EXPECT="cic-ref:$SC:prod-subnet" "$HERE/env/drive.sh" "$REL" relay adopt:instance >/dev/null
}
world() { python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); a=w['bootVolumeAttachments']; v=w['bootVolumes']; $1; json.dump(w,open(p,'w'))"; }
case_() { # <name> <python statement over w, a, v> <expect: sized|unsized>
  local name=$1; start; [ -z "$2" ] || world "$2"
  local before; before=$(wc -l < "$RT/stub-log/calls.jsonl")
  "$HERE/env/drive.sh" "$REL" relay set "$RT/rel/$REL/request-instance.json" > "$OUT/$name.line"
  local volreads; volreads=$(tail -n +$((before+1)) "$RT/stub-log/calls.jsonl" | grep -c '/bootVolumes/' || true)
  local attreads; attreads=$(tail -n +$((before+1)) "$RT/stub-log/calls.jsonl" | grep -c '/bootVolumeAttachments' || true)
  python3 -I "$HERE/measure/verdict.py" "$OUT/$name.line" "$OUT/$name.json" > "$OUT/$name.http"
  local size; size=$(python3 -I -c "
import json
d=json.load(open('$OUT/$name.json'))
def find(o):
    if isinstance(o,dict):
        if 'effective_config' in o and isinstance(o['effective_config'],dict): return o['effective_config']
        for v in o.values():
            r=find(v)
            if r is not None: return r
    return None
e=find(d) or {}
print((e.get('bootVolume') or {}).get('sizeInGBs','none'))")
  local acc="(no chain)"
  if grep -q "HTTP 200" "$OUT/$name.http"; then
    acc=$("$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$name" "$OUT/$name.json" "$OUT/known-chains" instance 2>&1 | tail -1 | sed 's/.*| evidence/evidence/')
  fi
  printf '%-28s attachment reads %s, volume reads %s | boot size in the answer: %-5s | %s | %s\n' "$name" "$attreads" "$volreads" "$size" "$(cat "$OUT/$name.http")" "$acc"
}
case_ positive-one-attached ""
case_ drift-volume-size "v[0]['sizeInGBs']=100"
case_ neg-listing-continues "w['bootAttachmentsHaveNextPage']=True"
case_ neg-two-attached "a.append(dict(a[0], id='ocid1.instancebootvolumeattachment.oc1.eu-frankfurt-1.second', bootVolumeId='ocid1.bootvolume.oc1.eu-frankfurt-1.demoboot000000002'))"
case_ neg-only-detached "a[0]['lifecycleState']='DETACHED'"
case_ neg-other-instances-attachment "a[0]['instanceId']='ocid1.instance.oc1.eu-frankfurt-1.someotherinstance'"
case_ neg-volume-id-not-a-volume "a[0]['bootVolumeId']='ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001'"
case_ neg-volume-id-with-a-path "a[0]['bootVolumeId']='ocid1.bootvolume.oc1.eu-frankfurt-1.x/../../instances/y'"
case_ neg-volume-not-found "w['bootVolumes']=[]"
case_ neg-no-attachment "w['bootVolumeAttachments']=[]"
