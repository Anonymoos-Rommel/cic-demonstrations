#!/usr/bin/env bash
# A fresh provider (world file) and a fresh relay of a release: nothing of an earlier run is left in either.
#   fresh.sh <release> <world.json> [relay-suffix]
set -euo pipefail
H=$(dirname "$0")
"$H/stub-up.sh" "$1" "$2" >/dev/null
"$H/relay-up.sh" "$1" "${3:-relay}" >/dev/null 2>&1
