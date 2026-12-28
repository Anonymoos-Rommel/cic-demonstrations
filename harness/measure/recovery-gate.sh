#!/usr/bin/env bash
# Item 4 of the E6.6 GO: a verdict the offline verifier does not accept in full (the observation's binding key is another one, so the workflow
# input's origin is not established) is not a basis of a recovery. The relay itself answers 200 and DRIFT for it; the gate is the operator's:
# the recovery starts only from a DRIFT chain whose full_acceptance is ACCEPTED. This script runs the same gate on the variant and records that
# no Decision is issued, so the ledger and the provider's writes do not change. The limit: the relay does not itself bind a Decision to a
# verified chain; the gate is in the operator's process (documented in E6-TERV.md).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:-good}; W=$RT/gate; rm -rf "${W:?}"; mkdir -p "$W"
python3 -I - "$RT/rel/$REL/request.json" "$W/variant.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1])); r["payload"]["binding"]["key_id"] += "x"; json.dump(r, open(sys.argv[2], "w"))
PY
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-initial.json" >/dev/null 2>&1
"$HERE/env/drive.sh" "$REL" relay adopt-vcn >/dev/null
python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['vcns'][0]['freeformTags']['env']='dev'; json.dump(w,open(p,'w'))"
B=$("$HERE/env/snapshot.sh" relay)
line=$("$HERE/env/drive.sh" "$REL" relay set "$W/variant.json")
python3 -I -c "
import json,sys; d=json.loads(sys.argv[1].replace('RESULT ','',1)); open('$W/r.json','w').write(json.dumps(d['answer'])); print('relay answer: HTTP', d['http'], d['answer'].get('verdicts') or d['answer'].get('verdict'))" "$line"
: > "$W/known"
V=$("$HERE/env/verify-new-chain.sh" "$REL" relay "$W/out" "$W/r.json" "$W/known" 2>&1 | tail -1)
echo "$V" | cut -c1-200
if echo "$V" | grep -q "full_acceptance: ACCEPTED"; then verdict=FAIL; echo "gate would OPEN"; else verdict=PASS; echo "gate closed: no Decision is issued"; fi
A=$("$HERE/env/snapshot.sh" relay)
echo "before: $B"; echo "after:  $A"
[ "$(echo "$B" | grep -o 'ledger=[0-9a-f]*')" = "$(echo "$A" | grep -o 'ledger=[0-9a-f]*')" ] && echo "$A" | grep -q 'provider_writes=0' || verdict=FAIL
printf 'recovery-gate-verifier-rejected\t%s\n' "$verdict"
