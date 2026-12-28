#!/usr/bin/env bash
# The exact source revision of the locally built WASM: the pinned Oracle commit is exported (git archive, no working-tree state), built with
# the pinned TinyGo builder image offline, and compared byte for byte with the artefact the demonstration runs. A name proves nothing.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
eval "ORACLE_TREE=$ORACLE_TREE; ORACLE_WASM=$ORACLE_WASM"
B=$(mktemp -d); trap 'rm -rf "${B:?}"' EXIT
git -C "$ORACLE_TREE" archive "$ORACLE_MODULE_COMMIT" | tar -x -C "$B"
docker run --rm --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -v "$B:/app" -w /app/module \
  wasm-release-contracts-builder sh -eu -c 'tinygo version; tinygo build -o module.wasm -target wasip1 -scheduler=none .'
echo "builder image id: $(docker image inspect wasm-release-contracts-builder --format '{{.Id}}')"
echo "rebuilt  sha256: $(sha256sum "$B/module/module.wasm" | cut -d' ' -f1)"
echo "artefact sha256: $(sha256sum "$ORACLE_WASM" | cut -d' ' -f1)"
# the raw bytes of a TinyGo build differ from run to run (measured); what the relay executes is the canonical form wasm-canon/v1, computed by
# the relay's own command from the pinned tree: that identity is what must be equal
eval "RELAY_TREE=$RELAY_TREE"
CANON=$(docker run --rm --network none --log-driver none -u "$(id -u):$(id -g)" -e HOME=/tmp -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e CGO_ENABLED=0 -e GOPROXY=off -e GOCACHE=/gc \
  -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gomod:/go/pkg/mod:ro" -v "${CIC_V0_CACHE:-$HOME/.cache/cic-v0}/gocache:/gc" -v "$RELAY_TREE:/src:ro" -v "$B:/t:ro" -v "$ORACLE_WASM:/a.wasm:ro" -w /src "$GO_IMAGE" \
  sh -c 'go build -o /tmp/wc ./cmd/wasmcanon && echo $(/tmp/wc digest </t/module/module.wasm) $(/tmp/wc digest </a.wasm)' </dev/null)
set -- $CANON
echo "executed digest of the rebuild : $1"
echo "executed digest of the artefact: $2"
cmp -s "$B/module/module.wasm" "$ORACLE_WASM" && echo "raw bytes: identical in this build" || echo "raw bytes: differ (TinyGo output is not byte-reproducible)"
[ "$1" = "$2" ] && echo "EXECUTED IDENTITY EQUAL: the artefact runs the code of commit $ORACLE_MODULE_COMMIT" || { echo "EXECUTED IDENTITY DIFFERS" >&2; exit 1; }
python3 -I - "$ORACLE_WASM" "$ORACLE_TREE/project.yaml" <<'PY'
import sys, re
b = open(sys.argv[1], "rb").read()
def leb(i):
    r = s = 0
    while True:
        x = b[i]; i += 1; r |= (x & 0x7f) << s; s += 7
        if not x & 0x80: return r, i
i = 8; imports = []; exports = []
while i < len(b):
    sid = b[i]; i += 1; n, i = leb(i); end = i + n
    if sid in (2, 7):
        c, j = leb(i)
        for _ in range(c):
            if sid == 2:
                l, j = leb(j); m = b[j:j+l].decode(); j += l; l, j = leb(j); f = b[j:j+l].decode(); j += l
                k = b[j]; j += 1
                if k == 0: _, j = leb(j)
                elif k == 1: j += 1; fl = b[j]; j += 1; _, j = leb(j); j = leb(j)[1] if fl & 1 else j
                elif k == 2: fl = b[j]; j += 1; _, j = leb(j); j = leb(j)[1] if fl & 1 else j
                else: j += 2
                imports.append(m + "." + f)
            else:
                l, j = leb(j); exports.append(b[j:j+l].decode()); j += l; j += 1; _, j = leb(j)
    i = end
print("wasm exports:", exports); print("wasm imports:", [x for x in imports if not x.startswith("wasi_")])
text = open(sys.argv[2]).read()
ops = re.search(r"operations:\n((?:\s+- \S+\n)+)", text).group(1).split()
ops = [o for o in ops if o != "-"]
print("manifest operations:", ops)
for o in ops:
    print("  %-22s in wasm text: %s" % (o, "yes" if o.encode() in b else "no (dispatched by the host or never run by the module)"))
print("module-run attachment read name present in wasm:", b"observe-attachments" in b, "| declared in manifest operations:", "observe-attachments" in ops)
PY
