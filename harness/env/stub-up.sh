#!/usr/bin/env bash
# Starts the synthetic provider on the isolated network at the provider address, with a world file the demonstration (and the "outside
# world", for a drift) may change, and a call log the measurements count. Needs the "good" release for the endpoint certificate.
#   stub-up.sh <release-name> <world.json>
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
REL=$RT/rel/${1:?release name}; WORLD=${2:?initial world.json}
docker rm -f cic-demo-stub >/dev/null 2>&1 || true
mkdir -p "$RT/stub-state" "$RT/stub-log"; : > "$RT/stub-log/calls.jsonl"; cp "$WORLD" "$RT/stub-state/world.json"; chmod 666 "$RT/stub-state/world.json" "$RT/stub-log/calls.jsonl"
docker run -d --name cic-demo-stub --network "$DEMO_NET" --ip "$PROVIDER_IP" --log-driver none -u "$(id -u):$(id -g)" \
  -v "$REL/stub:/stub:ro" -v "$RT/stub-state:/state" -v "$RT/stub-log:/log" -v "$HERE/provider-sim/stub.py:/stub.py:ro" python:3.11 python3 -I /stub.py >/dev/null
echo "stub provider up at $PROVIDER_IP:443 ($PROVIDER_HOST on the network); calls: $RT/stub-log/calls.jsonl"
