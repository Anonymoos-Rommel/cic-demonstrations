#!/usr/bin/env bash
# What a refused step must leave unchanged: the digest of the relay's ledger files and the number of packages, and the provider's call counts
# (reads and writes apart). Prints one line.   snapshot.sh <relay-container-suffix>
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
C=cic-demo-${1:?suffix}
L=$(docker exec "$C" sh -c 'cat /run-demo/state/ledger/approvals.* 2>/dev/null | sha256sum | cut -c1-16')
P=$(docker exec "$C" sh -c 'ls /run-demo/state/packages 2>/dev/null | wc -l')
R=$(grep -c '"method": "GET"' "$RT/stub-log/calls.jsonl" || true); W=$(grep -vc '"method": "GET"' "$RT/stub-log/calls.jsonl" || true)
echo "ledger=$L packages=$P provider_reads=$R provider_writes=$W"
