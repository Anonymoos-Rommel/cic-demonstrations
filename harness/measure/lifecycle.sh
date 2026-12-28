#!/usr/bin/env bash
# The controlled-write lifecycle of the three kinds on the running relay and one provider: create (the parent named by role in the signed
# intent, the identifier resolved by the relay's ledger), refused deletes of a parent while a dependent holds it, the deletes in reverse order
# each closed on the host's own read of the absence, and the same intents again. The script only sequences the driver's steps and reads its
# RESULT lines; the relay decides every step, the provider's call log is the witness.
#   lifecycle.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}; OUT=${2:?}; mkdir -p "$OUT"; : > "$OUT/lifecycle.tsv"
SCOPE=$(python3 -I -c "import json,sys; print(json.load(open('$RT/rel/$REL/release.json'))['vcn_scope_id'])")
role() { echo "cic-ref:$SCOPE:$1"; }
field() { python3 -I -c "
import json,sys
l=sys.stdin.read().strip().replace('RESULT ','',1); d=json.loads(l) if l else {}
a=d
path='$1'.split('.')
for p in path:
    a=a.get(p) if isinstance(a,dict) else None
print('' if a is None else (json.dumps(a) if isinstance(a,(dict,list)) else a))"; }
log() { printf '%s\t%s\n' "$1" "$2" | tee -a "$OUT/lifecycle.tsv"; }
step() { # <name> <expect ok|refused> <env...> -- <step>  ; echoes the RESULT line
  local name=$1 expect=$2; shift 2; local line http
  line=$(env "$@" "$HERE/env/drive.sh" "$REL" relay "${STEPNAME}" || true); echo "$line" > "$OUT/$name.line"
  http=$(echo "$line" | field http 2>/dev/null || echo 0); [ -n "$http" ] || http=0
  if [ "$expect" = ok ]; then [ "$http" = 200 ] && log "$name" "PASS http=$http" || { log "$name" "FAIL http=$http"; }; else [ "$http" != 200 ] && log "$name" "PASS refused http=$http $(echo "$line" | field answer.delete.error.code) $(echo "$line" | field answer.delete.error.detail | cut -c1-80)" || log "$name" "FAIL http=$http"; fi
  LAST=$line
}
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-empty.json"
life() { # <suffix>
  STEPNAME=create:vcn; step "$1-create-vcn" ok; VCN_AD=$(echo "$LAST" | field answer.approval_digest); VCN_ID=$(echo "$LAST" | field answer.bound.object); VCN_ID=${VCN_ID#obj|}
  STEPNAME=create:subnet; step "$1-create-subnet" ok CIC_DEMO_PARENT="$(role prod-vcn)"; SUB_AD=$(echo "$LAST" | field answer.approval_digest); SUB_ID=$(echo "$LAST" | field answer.bound.object); SUB_ID=${SUB_ID#obj|}
  STEPNAME=create:instance; step "$1-create-instance" ok CIC_DEMO_PARENT="$(role prod-subnet)"; INS_AD=$(echo "$LAST" | field answer.approval_digest); INS_ID=$(echo "$LAST" | field answer.bound.object); INS_ID=${INS_ID#obj|}
  echo "$VCN_ID $SUB_ID $INS_ID" > "$OUT/$1.ids"
}
dele() { # <suffix> <kind> <ad> <id> <expect>
  STEPNAME=delete:$2; step "$1-delete-$2-$5" "$5" CIC_DEMO_ORIGIN=create CIC_DEMO_APPROVAL="$3" CIC_DEMO_RESOURCE="$4"
  DEL_AD=$(echo "$LAST" | field answer.approval_digest); DEL_DEC=$(echo "$LAST" | field answer.decision)
  if [ "$5" = ok ]; then STEPNAME=close:$2; step "$1-close-$2" ok CIC_DEMO_APPROVAL="$DEL_AD" CIC_DEMO_DECISION="$DEL_DEC"; fi
}
life first
dele first vcn "$VCN_AD" "$VCN_ID" refused
dele first subnet "$SUB_AD" "$SUB_ID" refused
dele first instance "$INS_AD" "$INS_ID" ok
dele first subnet "$SUB_AD" "$SUB_ID" ok
dele first vcn "$VCN_AD" "$VCN_ID" ok
life second
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
echo "provider writes: $(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true)"
