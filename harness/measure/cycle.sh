#!/usr/bin/env bash
# CONFORMANT -> DRIFT -> (restored) on the running relay and one provider, each judgment taken from a chain the run recorded and verified
# offline by the independent verifier. The drift is made OUTSIDE the relay (a change of the provider's world file: the env tag). The restoration
# step here is the provider's own side and is NOT the authorised recovery through CIC: that route is a documented bridge break (E6-TERV §10).
#   cycle.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}; OUT=${2:?}; mkdir -p "$OUT"; : > "$OUT/known-chains"
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-initial.json"
"$HERE/env/drive.sh" "$REL" relay adopt-vcn > /dev/null
world() { python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['vcns'][0]['freeformTags']['env']='$1'; json.dump(w,open(p,'w'))"; }
i=0
for phase in conformant:prod drift:dev restored-outside-CIC:prod; do
  i=$((i+1)); name=${phase%%:*}; env=${phase##*:}
  [ "$i" = 1 ] || world "$env"
  "$HERE/env/drive.sh" "$REL" relay set > "$OUT/$i-$name.line"
  python3 -I -c "
import json; d=json.loads(open('$OUT/$i-$name.line').read().replace('RESULT ','',1)); open('$OUT/$i-$name.response.json','w').write(json.dumps(d['answer'])); print('$i $name: HTTP', d['http'])"
  "$HERE/env/verify-new-chain.sh" "$REL" relay "$OUT/$i-$name" "$OUT/$i-$name.response.json" "$OUT/known-chains"
done
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
echo "provider writes during the cycle: $(grep -vc '"method": "GET"' "$OUT/provider-calls.jsonl" || true)"
