#!/usr/bin/env bash
# Collects what a run left in a running relay (trace, audit, ledger state) into a directory laid out the way the M1 checker reads it,
# and runs that checker (the independent offline verifier o1verify over the package built from the recorded chain). It judges nothing itself.
#   collect.sh <release-name> <relay-suffix> <outdir> <response-file>
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
eval "RELAY_TREE=$RELAY_TREE"
REL=$RT/rel/${1:?release}; SUF=${2:?suffix}; OUT=${3:?outdir}; RESP=${4:?response file}
[ ! -e "$OUT" ] || { echo "REFUSED: $OUT exists" >&2; exit 2; }
mkdir -p "$OUT/run" "$OUT/release"
docker exec "cic-demo-$SUF" tar -C /run-demo -cf - trace state 2>/dev/null | tar -x -C "$OUT/run"
cp "$RESP" "$OUT/run/response.json"
cp -r "$REL/verify" "$OUT/release/verify"
if [ ! -x "$RT/bin/o1verify" ]; then
  docker run --rm -i --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e CGO_ENABLED=0 -e GOPROXY=off -e GOCACHE=/gc \
    -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gomod:/go/pkg/mod:ro" -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gocache:/gc" -v "$RELAY_TREE:/src:ro" -v "$RT/bin:/out" -w /src "$GO_IMAGE" go build -trimpath -o /out/o1verify ./cmd/o1verify </dev/null
fi
python3 -I -B "$RELAY_TREE/scripts/m1_check_run.py" "$OUT" "$RELAY_TREE" "$RT/bin/o1verify" 2>&1 || true
