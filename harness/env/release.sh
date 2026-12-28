#!/usr/bin/env bash
# Builds the relay binary from the pinned tree, exports the operator configuration of the tested flow and writes the run's own release
# material (PKI, module install, trust inputs, keys) into $RT/rel/<name>. Run time only: nothing it writes is kept in the repository.
#   release.sh <name>
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
NAME=${1:?a name for this release directory}
eval "RELAY_TREE=$RELAY_TREE; ORACLE_TREE=$ORACLE_TREE; ORACLE_WASM=$ORACLE_WASM; ENGINE_BIN=$ENGINE_BIN; TARGET_JSON=$TARGET_JSON"
[ "$(sha256sum "$ENGINE_BIN" | cut -d" " -f1)" = "$ENGINE_SHA256" ] || { echo "REFUSED: the evaluator binary is not the pinned one" >&2; exit 2; }
# DEMO_DEV=1 lets a development run use an unpinned tree; the release it writes is marked and no result of it counts
[ -z "${DEMO_DEV:-}" ] || echo "DEV RUN: the trees are not checked against the pins" >&2
for t in "$RELAY_TREE:$RELAY_COMMIT" "$ORACLE_TREE:$ORACLE_MODULE_COMMIT"; do
  [ -z "${DEMO_DEV:-}" ] || continue
  d=${t%%:*}; want=${t##*:}
  [ "$(git -C "$d" rev-parse HEAD | cut -c1-${#want})" = "$want" ] || { echo "REFUSED: $d is not at the pinned commit $want" >&2; exit 2; }
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "REFUSED: $d has local changes" >&2; exit 2; }
done
mkdir -p "$RT/bin" "$RT/rel" "$RT/tpl"
GO=(docker run --rm -i --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e CGO_ENABLED=0 -e GOPROXY=off -e GOCACHE=/gc
  -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gomod:/go/pkg/mod:ro" -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gocache:/gc" -v "$RELAY_TREE:/src:ro" -w /src)
if [ ! -x "$RT/bin/relay" ]; then
  "${GO[@]}" -v "$RT/bin:/out" "$GO_IMAGE" go build -trimpath -o /out/relay ./cmd/relay </dev/null
  sha256sum "$RT/bin/relay" | cut -d' ' -f1 > "$RT/bin/relay.sha256"
fi
if [ ! -f "$RT/tpl/export-manifest.json" ]; then
  "${GO[@]}" -v "$ORACLE_TREE:/m:ro" -v "$ORACLE_WASM:/w.wasm:ro" -v "$RT/tpl:/exp" -e CIC_ORACLE_MODULE=/m -e CIC_ORACLE_WASM=/w.wasm -e CIC_DEMO_EXPORT_DIR=/exp \
    "$GO_IMAGE" go test -count=1 -run TestExportDemoConfiguration ./cmd/relay/ </dev/null | grep -v level=
fi
[ ! -e "$RT/rel/$NAME" ] || { echo "REFUSED: $RT/rel/$NAME exists" >&2; exit 2; }
# the signed material of the one object (synthetic signers of the M1 vector writer, named as such; never a CIC trust anchor)
mkdir -p "$RT/vec"; rm -f "${RT:?}/vec/$NAME.json"
eval "REGISTRY_TREE=$REGISTRY_TREE; TARGET_SUBNET_JSON=$TARGET_SUBNET_JSON"
python3 -I -B "$RELAY_TREE/scripts/demo_kind_vectors.py" "$TARGET_JSON" "$TARGET_SUBNET_JSON" "$REGISTRY_TREE" "$REGISTRY_COMMIT" "$RT/vec/$NAME.json" "$(dirname "$TARGET_SUBNET_JSON")/target-instance.json" >/dev/null
"${GO[@]}" -v "$ORACLE_TREE:/m:ro" -v "$ORACLE_WASM:/w.wasm:ro" -v "$ENGINE_BIN:/e:ro" -v "$RT/vec/$NAME.json:/v.json:ro" -v "$RT/tpl:/tpl:ro" -v "$RT/rel:/out" -e CIC_ORACLE_MODULE=/m -e CIC_ORACLE_WASM=/w.wasm \
  -e CIC_DEMO_ENGINE_BIN=/e -e CIC_M1_VECTORS=/v.json -e CIC_DEMO_TEMPLATE_DIR=/tpl -e CIC_DEMO_MOUNT=/demo -e "CIC_DEMO_RELEASE_OUT=/out/$NAME" "$GO_IMAGE" go test -count=1 -run TestDemoWriteRelease ./cmd/relay/ </dev/null | grep -v level=
echo "release $RT/rel/$NAME written; relay binary sha256 $(cat "$RT/bin/relay.sha256")"
