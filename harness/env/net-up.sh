#!/usr/bin/env bash
# The isolated demo network: --internal means the containers on it have no route to anything outside it.
set -euo pipefail
. "$(dirname "$0")/_lib.sh"
if docker network inspect "$DEMO_NET" >/dev/null 2>&1; then echo "network $DEMO_NET exists"; exit 0; fi
docker network create --internal --subnet "$DEMO_SUBNET" "$DEMO_NET" >/dev/null
echo "network $DEMO_NET up ($DEMO_SUBNET, internal)"
