#!/usr/bin/env bash
# The semantic chain of the one VCN on the running relay: adoption (ledger) -> observation of the adopted object -> Forms/Engine verdict ->
# offline verification of the recorded evidence, then the identity check across ledger, signed material, provider call and evidence.
# The result is read from the relay's answer and from the independent verifier; nothing here decides it.
#   semantic-chain.sh <release> <outdir>
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?release}; OUT=${2:?outdir}
"$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-initial.json"
"$HERE/env/drive.sh" "$REL" relay adopt-vcn > "$RT/adopt.line"
mkdir -p "$OUT"; cp "$RT/adopt.line" "$OUT/adopt.line"
"$HERE/env/drive.sh" "$REL" relay set > "$RT/set.line"; cp "$RT/set.line" "$OUT/set.line"
python3 -I -c "
import json,sys; d=json.loads(open('$RT/set.line').read().replace('RESULT ','',1)); print('POST /set: HTTP', d['http']); open('$RT/set.response.json','w').write(json.dumps(d['answer']))"
"$HERE/env/collect.sh" "$REL" relay "$OUT/run" "$RT/set.response.json"
cp "$RT/stub-log/calls.jsonl" "$OUT/provider-calls.jsonl"
python3 -I "$HERE/measure/identity.py" "$RT/rel/$REL" "$OUT"
