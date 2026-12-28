#!/usr/bin/env bash
# The negative measurement of the CREATE of the VCN on the running relay, with the provider's own call log as the witness: an Approval that
# has expired, an Approval of a key that holds only the writer role, a module input whose marker is not the host's, and a valid create of a
# name the ledger already holds (the adopted VCN). After each refusal the ledger digest is unchanged and the provider received NO write
# (no request but GET); the control, the valid create on an empty provider, must end COMPLETED with exactly one write.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:-good}; RESULT=$HERE/measure/create-negative.result.tsv; : > "$RESULT"
run() { # <name> <world> <adopt:yes|no> <step> <expect refused|completed>
  local name=$1 world=$2 adopt=$3 stepname=$4 expect=$5 before after line http code verdict lb la wb wa
  "$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/$world"
  [ "$adopt" = no ] || "$HERE/env/drive.sh" "$REL" relay adopt-vcn >/dev/null
  before=$("$HERE/env/snapshot.sh" relay)
  line=$("$HERE/env/drive.sh" "$REL" relay "$stepname" || true)
  after=$("$HERE/env/snapshot.sh" relay)
  read -r http code < <(python3 -I -c 'import sys,json; l=sys.stdin.read().strip().replace("RESULT ","",1); d=json.loads(l) if l else {}; a=d.get("answer") or {}; e=a.get("error") if isinstance(a.get("error"),dict) else {}; print(d.get("http","none"), e.get("code","") or a.get("state",""))' <<<"$line")
  lb=${before%% *}; la=${after%% *}; wb=${before##*provider_writes=}; wa=${after##*provider_writes=}
  if [ "$expect" = refused ]; then
    [ "$http" != 200 ] && [ "$lb" = "$la" ] && [ "$wb" = "$wa" ] && verdict=PASS || verdict=FAIL
  else
    [ "$http" = 200 ] && [ "$code" = COMPLETED ] && [ "$((wa - wb))" -eq 1 ] && [ "$lb" != "$la" ] && verdict=PASS || verdict=FAIL
  fi
  printf '%s\t%s\thttp=%s\t%s\tledger %s->%s\tprovider writes %s->%s\n' "$name" "$verdict" "$http" "$code" "${lb#ledger=}" "${la#ledger=}" "$wb" "$wa" | tee -a "$RESULT"
}
run control-valid-create             world-empty.json   no  create-vcn                      completed
run expired-approval-in-window       world-empty.json   no  create-vcn-expired-in-window    refused
run writer-only-signer               world-empty.json   no  create-vcn-writer-signs         refused
run marker-not-the-hosts             world-empty.json   no  create-vcn-foreign-marker       refused
run name-held-by-the-adoption        world-initial.json yes create-vcn                      refused
