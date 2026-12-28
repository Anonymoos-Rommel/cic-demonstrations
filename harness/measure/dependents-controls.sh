#!/usr/bin/env bash
# The F-04 dependents controls of the three kinds on the running relay and one provider (the Oracle module profile declares the reads, the
# delete targets pin them, the package policies pin the same): per kind a positive control (nothing depends on the object, the delete goes and
# closes), and negatives that must leave the provider with ZERO writes:
#   - a dependent that appeared at the provider OUTSIDE the relay (external connection drift: an attachment, a private IP, a subnet nothing of the
#     relay's ledger knows),
#   - a listing that continues on another page (the evidence does not show the dependents whole),
#   - a delete sent without the evidence, and one with an evidence the caller made, and one with a dependents list of the caller's own beside the host's evidence.
# The ledger of the relay knows no dependents in any negative: the refusal rests on the host's own read. The provider's call log is the witness.
#   dependents-controls.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}; OUT=${2:?}; mkdir -p "$OUT"; RESULT=$OUT/result.tsv; : > "$RESULT"
SCOPE=$(python3 -I -c "import json; print(json.load(open('$RT/rel/$REL/release.json'))['vcn_scope_id'])")
role() { echo "cic-ref:$SCOPE:$1"; }
field() { python3 -I -c "
import json,sys
l=sys.stdin.read().strip().replace('RESULT ','',1); d=json.loads(l) if l else {}
a=d
for p in '$1'.split('.'):
    a=a.get(p) if isinstance(a,dict) else None
print('' if a is None else (json.dumps(a) if isinstance(a,(dict,list)) else a))"; }
writes() { grep -vc '"method": "GET"' "$RT/stub-log/calls.jsonl" || true; }
world() { python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); $1; json.dump(w,open(p,'w'),sort_keys=True,indent=1)"; }
LAST=; CODE=
ask() { # <name> <kind> <approval> <id> [env...]  -> LAST = the RESULT line of the delete step
  local name=$1 kind=$2 ad=$3 id=$4; shift 4
  LAST=$(env CIC_DEMO_ORIGIN=create CIC_DEMO_APPROVAL="$ad" CIC_DEMO_RESOURCE="$id" "$@" "$HERE/env/drive.sh" "$REL" relay "delete:$kind" || true); echo "$LAST" > "$OUT/$name.line"
}
refused() { # <name> <kind> <approval> <id> <want-code> [env...]
  local name=$1 want=$5 w0 w1 http code; w0=$(writes); ask "$name" "$2" "$3" "$4" "${@:6}"; w1=$(writes)
  http=$(echo "$LAST" | field http 2>/dev/null || echo 0); code=$(echo "$LAST" | field answer.delete.error.code 2>/dev/null || true)
  [ -n "$code" ] || code=$(echo "$LAST" | field answer.error.code 2>/dev/null || true)
  local res=FAIL; [ "$http" != 200 ] && [ "$code" = "$want" ] && [ "$w1" = "$w0" ] && res=PASS
  printf '%s\t%s\thttp=%s\tcode=%s\twanted=%s\tprovider writes=%s\n' "$name" "$res" "$http" "$code" "$want" "$((w1 - w0))" | tee -a "$RESULT"
}
goes() { # <name> <kind> <approval> <id>   the delete goes through, closes on the host's read of the absence, and is the only provider write
  local name=$1 w0 w1 http dad dec; w0=$(writes); ask "$name" "$2" "$3" "$4"
  http=$(echo "$LAST" | field http 2>/dev/null || echo 0); dad=$(echo "$LAST" | field answer.approval_digest); dec=$(echo "$LAST" | field answer.decision)
  local res=FAIL cl=
  if [ "$http" = 200 ]; then
    cl=$(CIC_DEMO_APPROVAL="$dad" CIC_DEMO_DECISION="$dec" "$HERE/env/drive.sh" "$REL" relay "close:$2" || true); echo "$cl" > "$OUT/$name-close.line"
    [ "$(echo "$cl" | field http 2>/dev/null || echo 0)" = 200 ] && res=PASS
  fi
  w1=$(writes)
  [ "$((w1 - w0))" = 1 ] || res=FAIL
  printf '%s\t%s\thttp=%s\tclosed=%s\tprovider writes=%s\n' "$name" "$res" "$http" "$([ -n "$cl" ] && echo "$cl" | field http 2>/dev/null || echo -)" "$((w1 - w0))" | tee -a "$RESULT"
}
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-empty.json"
mk() { # <kind> [env...] -> LAST
  local kind=$1; shift; LAST=$(env "$@" "$HERE/env/drive.sh" "$REL" relay "create:$kind" || true)
  AD=$(echo "$LAST" | field answer.approval_digest); ID=$(echo "$LAST" | field answer.bound.object); ID=${ID#obj|}
}
mk vcn;                              VCN_AD=$AD; VCN_ID=$ID
mk subnet CIC_DEMO_PARENT="$(role prod-vcn)";    SUB_AD=$AD; SUB_ID=$ID
mk instance CIC_DEMO_PARENT="$(role prod-subnet)"; INS_AD=$AD; INS_ID=$ID
echo "objects: $VCN_ID $SUB_ID $INS_ID" > "$OUT/ids"
EXT=ocid1.external.oc1.eu-frankfurt-1.notmanagedbycic
# --- the instance
world "w.setdefault('volumeAttachments',[]).append({'id':'ocid1.volumeattachment.oc1.eu-frankfurt-1.external1','instanceId':'$INS_ID','compartmentId':'$SCOPE','lifecycleState':'ATTACHED'})"
refused instance-external-volume-attachment instance "$INS_AD" "$INS_ID" DEPENDENTS_PRESENT
world "w['volumeAttachments']=[]; w['volumeAttachmentsHaveNextPage']=True"
refused instance-listing-continues instance "$INS_AD" "$INS_ID" DEPENDENTS_NOT_PROVEN
world "w['volumeAttachmentsHaveNextPage']=False"
refused instance-evidence-omitted instance "$INS_AD" "$INS_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=omit
refused instance-evidence-forged instance "$INS_AD" "$INS_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=forged
refused instance-list-by-the-caller instance "$INS_AD" "$INS_ID" DEPENDENTS_CALLER_SUPPLIED CIC_DEMO_DEPENDENTS=list
goes instance-positive instance "$INS_AD" "$INS_ID"
# --- the subnet (the instance is gone: the ledger knows no dependents)
world "w.setdefault('privateIps',[]).append({'id':'$EXT','subnetId':'$SUB_ID','compartmentId':'$SCOPE','isPrimary':False,'lifecycleState':'AVAILABLE'})"
refused subnet-unmanaged-private-ip subnet "$SUB_AD" "$SUB_ID" DEPENDENTS_PRESENT
world "w['privateIps']=[]; w['privateIpsHaveNextPage']=True"
refused subnet-listing-continues subnet "$SUB_AD" "$SUB_ID" DEPENDENTS_NOT_PROVEN
world "w['privateIpsHaveNextPage']=False"
refused subnet-evidence-omitted subnet "$SUB_AD" "$SUB_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=omit
refused subnet-evidence-forged subnet "$SUB_AD" "$SUB_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=forged
refused subnet-list-by-the-caller subnet "$SUB_AD" "$SUB_ID" DEPENDENTS_CALLER_SUPPLIED CIC_DEMO_DEPENDENTS=list
goes subnet-positive subnet "$SUB_AD" "$SUB_ID"
# --- the VCN (the subnet is gone: the ledger knows no dependents)
world "w.setdefault('subnets',[]).append({'id':'ocid1.subnet.oc1.eu-frankfurt-1.external1','vcnId':'$VCN_ID','compartmentId':'$SCOPE','displayName':'made-by-hand','lifecycleState':'AVAILABLE'})"
refused vcn-unmanaged-subnet vcn "$VCN_AD" "$VCN_ID" DEPENDENTS_PRESENT
world "w['subnets']=[s for s in w['subnets'] if s['id']!='ocid1.subnet.oc1.eu-frankfurt-1.external1']; w['subnetsHaveNextPage']=True"
refused vcn-listing-continues vcn "$VCN_AD" "$VCN_ID" DEPENDENTS_NOT_PROVEN
world "w['subnetsHaveNextPage']=False"
refused vcn-evidence-omitted vcn "$VCN_AD" "$VCN_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=omit
refused vcn-evidence-forged vcn "$VCN_AD" "$VCN_ID" DEPENDENTS_NOT_PROVEN CIC_DEMO_DEPENDENTS=forged
refused vcn-list-by-the-caller vcn "$VCN_AD" "$VCN_ID" DEPENDENTS_CALLER_SUPPLIED CIC_DEMO_DEPENDENTS=list
goes vcn-positive vcn "$VCN_AD" "$VCN_ID"
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
echo "PASS $(grep -c $'\tPASS\t' "$RESULT") of $(wc -l < "$RESULT"); provider writes in all: $(writes)"
