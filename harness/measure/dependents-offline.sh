#!/usr/bin/env bash
# The offline verifier holds the same proof condition as the relay (F-04). Two halves, one relay each, one provider each:
#   1. the relay of <release> (delete targets and package policies pin the dependents reads) has written the delete packages of dependents-controls.sh:
#      every one of them is verified offline under its kind's pinned policy and must be ACCEPTED (the package carries the host's read and its authority);
#   2. the relay of <old-release> (a configuration that pins no dependents read) deletes a VCN and writes a delete package WITHOUT the evidence; that
#      package is verified under the old policy (ACCEPTED: nothing was pinned) and under the policy of <release> (must be REFUSED for the missing
#      dependents evidence): a package made without the evidence does not pass the pinned condition.
#   dependents-offline.sh <release> <old-release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
eval "RELAY_TREE=$RELAY_TREE"
REL=${1:?}; OLD=${2:?}; OUT=${3:?}
[ ! -e "$OUT" ] || { echo "REFUSED: $OUT exists" >&2; exit 2; }
mkdir -p "$OUT"; RESULT=$OUT/result.tsv; : > "$RESULT"
verify() { # <package dir> <policy> <outfile> -> exit code of m5verify
  "$RT/bin/m5verify" --kind delete --facts --package "$1" --policy "$2" > "$3" 2>&1
}
# --- 1: the packages of the running relay of <release>, copied out as they are (the controls ran on it; the relay is still up)
"$HERE/measure/packages-verify.sh" "$REL" relay "$OUT/pinned" > "$OUT/pinned.tsv"
n=0
while IFS=$'\t' read -r base kind owner verdict _; do
  [ "$kind" = delete ] || continue
  n=$((n + 1)); res=FAIL; [ "$verdict" = ACCEPTED ] && grep -q '^    "dependents",' "$OUT/pinned/$base.$owner.out" && res=PASS
  printf 'pinned-%s\t%s\t%s verified offline as %s (the check of the dependents evidence ran)\n' "$base" "$res" "$verdict" "$owner" | tee -a "$RESULT"
done < "$OUT/pinned.tsv"
[ "$n" -ge 3 ] || { printf 'pinned-delete-packages\tFAIL\t%s delete packages, wanted at least 3\n' "$n" | tee -a "$RESULT"; }
# --- 2: a delete package made without the evidence, verified under the pinned policy
SCOPE=$(python3 -I -c "import json; print(json.load(open('$RT/rel/$OLD/release.json'))['vcn_scope_id'])")
"$HERE/env/fresh.sh" "$OLD" "$HERE/provider-sim/world-empty.json"
field() { python3 -I -c "
import json,sys
l=sys.stdin.read().strip().replace('RESULT ','',1); d=json.loads(l) if l else {}
a=d
for p in '$1'.split('.'):
    a=a.get(p) if isinstance(a,dict) else None
print('' if a is None else (json.dumps(a) if isinstance(a,(dict,list)) else a))"; }
C=$("$HERE/env/drive.sh" "$OLD" relay create:vcn || true); AD=$(echo "$C" | field answer.approval_digest); ID=$(echo "$C" | field answer.bound.object); ID=${ID#obj|}
# a subnet nothing of the relay's ledger knows is made at the provider: the old configuration cannot see it, so the delete goes (the control that
# shows the pin is what stops it, and that the missing evidence is the only difference)
python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w.setdefault('subnets',[]).append({'id':'ocid1.subnet.oc1.eu-frankfurt-1.external1','vcnId':'$ID','compartmentId':'$SCOPE','displayName':'made-by-hand','lifecycleState':'AVAILABLE'}); json.dump(w,open(p,'w'),sort_keys=True,indent=1)"
D=$(CIC_DEMO_ORIGIN=create CIC_DEMO_APPROVAL="$AD" CIC_DEMO_RESOURCE="$ID" "$HERE/env/drive.sh" "$OLD" relay delete:vcn || true)
CL=$(CIC_DEMO_APPROVAL="$(echo "$D" | field answer.approval_digest)" CIC_DEMO_DECISION="$(echo "$D" | field answer.decision)" "$HERE/env/drive.sh" "$OLD" relay close:vcn || true)
printf 'unpinned-delete-with-an-unmanaged-subnet\t%s\tthe old configuration deletes a VCN that has a subnet it never saw (http %s, closed %s)\n' "$([ "$(echo "$D" | field http)" = 200 ] && [ "$(echo "$CL" | field http)" = 200 ] && echo PASS || echo FAIL)" "$(echo "$D" | field http)" "$(echo "$CL" | field http)" | tee -a "$RESULT"
[ "$(echo "$CL" | field http)" = 200 ] || { printf 'unpinned-delete\tFAIL\tthe delete of the old configuration did not close\n' | tee -a "$RESULT"; exit 1; }
"$HERE/measure/packages-verify.sh" "$OLD" relay "$OUT/unpinned" > "$OUT/unpinned.tsv"
pkg=$(awk -F'\t' '$2=="delete"{print $1}' "$OUT/unpinned.tsv" | head -1)
[ -n "$pkg" ] || { printf 'unpinned-delete\tFAIL\tno delete package\n' | tee -a "$RESULT"; exit 1; }
res=FAIL; verify "$OUT/unpinned/state/packages/$pkg" "$RT/rel/$OLD/config/package-policy.json" "$OUT/unpinned-under-old.out" && res=PASS
printf 'unpinned-package-under-the-old-policy\t%s\tACCEPTED expected: nothing was pinned\n' "$res" | tee -a "$RESULT"
res=FAIL; if verify "$OUT/unpinned/state/packages/$pkg" "$RT/rel/$REL/config/package-policy.json" "$OUT/unpinned-under-pinned.out"; then :; elif grep -q '"detail": "dependents' "$OUT/unpinned-under-pinned.out"; then res=PASS; fi
printf 'unpinned-package-under-the-pinned-policy\t%s\tREFUSED for the dependents evidence expected: %s\n' "$res" "$(grep -E '"(code|detail)"' "$OUT/unpinned-under-pinned.out" | tr -s ' \n' ' ' | cut -c1-200)" | tee -a "$RESULT"
echo "PASS $(grep -c $'\tPASS\t' "$RESULT") of $(wc -l < "$RESULT")"
