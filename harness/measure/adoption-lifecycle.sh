#!/usr/bin/env bash
# Three objects that exist outside the relay are adopted (the host's own reads show each in its parent; the subnet's role is stated in the
# signed AdoptDecision of the instance), the parents cannot be deleted while an adopted dependent stands, and the deletes in the right order
# release each. The script only sequences the driver's steps; the relay decides every step.
#   adoption-lifecycle.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}; OUT=${2:?}; mkdir -p "$OUT"; : > "$OUT/adoption.tsv"
SCOPE=$(python3 -I -c "import json; print(json.load(open('$RT/rel/$REL/release.json'))['vcn_scope_id'])")
VCN=ocid1.vcn.oc1.eu-frankfurt-1.demovcn00000001; SUB=ocid1.subnet.oc1.eu-frankfurt-1.demosubnet0000001; INS=ocid1.instance.oc1.eu-frankfurt-1.demoinstance000001
field() { python3 -I -c "
import json,sys
l=sys.stdin.read().strip().replace('RESULT ','',1); a=json.loads(l) if l else {}
for p in '$1'.split('.'):
    a=a.get(p) if isinstance(a,dict) else None
print('' if a is None else (json.dumps(a) if isinstance(a,(dict,list)) else a))"; }
log() { printf '%s\t%s\n' "$1" "$2" | tee -a "$OUT/adoption.tsv"; }
step() { local name=$1 expect=$2 http; shift 2
  LAST=$(env "$@" "$HERE/env/drive.sh" "$REL" relay "$STEPNAME" || true); echo "$LAST" > "$OUT/$name.line"
  http=$(echo "$LAST" | field http 2>/dev/null || echo 0); [ -n "$http" ] || http=0
  if [ "$expect" = ok ]; then [ "$http" = 200 ] && log "$name" "PASS http=$http" || log "$name" "FAIL http=$http"
  else [ "$http" != 200 ] && log "$name" "PASS refused http=$http $(echo "$LAST" | field answer.delete.error.code)" || log "$name" "FAIL http=$http"; fi; }
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-three.json"
STEPNAME=adopt:vcn; step adopt-vcn ok CIC_DEMO_RESOURCE=$VCN; VCN_AD=$(echo "$LAST" | field answer.approval_digest)
STEPNAME=adopt:subnet; step adopt-subnet ok CIC_DEMO_RESOURCE=$SUB; SUB_AD=$(echo "$LAST" | field answer.approval_digest)
STEPNAME=adopt:instance; step adopt-instance ok CIC_DEMO_RESOURCE=$INS CIC_DEMO_EXPECT="cic-ref:$SCOPE:prod-subnet"; INS_AD=$(echo "$LAST" | field answer.approval_digest)
dele() { # <kind> <ad> <id> <expect>
  STEPNAME=delete:$1; step "delete-$1-$4" "$4" CIC_DEMO_ORIGIN=adopted CIC_DEMO_APPROVAL="$2" CIC_DEMO_RESOURCE="$3"
  if [ "$4" = ok ]; then STEPNAME=close:$1; step "close-$1" ok CIC_DEMO_APPROVAL="$(echo "$LAST" | field answer.approval_digest)" CIC_DEMO_DECISION="$(echo "$LAST" | field answer.decision)"; fi; }
dele vcn "$VCN_AD" "$VCN" refused
dele subnet "$SUB_AD" "$SUB" refused
dele instance "$INS_AD" "$INS" ok
dele subnet "$SUB_AD" "$SUB" ok
dele vcn "$VCN_AD" "$VCN" ok
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
echo "provider writes: $(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true)"
