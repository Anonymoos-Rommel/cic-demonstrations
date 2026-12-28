#!/usr/bin/env bash
# Refusals of the recovery update, each on a fresh relay and provider that stand in the DRIFT state: the Decision, the ledger and the provider's
# writes are counted before and after. Every case but the control must leave both unchanged.
#   recovery-negative.sh <release>
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:?}
j() { python3 -I -c "import sys,json; d=json.loads(sys.stdin.read().replace('RESULT ','',1)); print(eval(sys.argv[1]))" "$1"; }
case_() { # <name> <step> <tag> <to> <expect-http>
  "$HERE/env/fresh.sh" "$REL" "$HERE/provider-sim/world-initial.json" >/dev/null 2>&1
  "$HERE/env/drive.sh" "$REL" relay adopt-vcn >/dev/null
  python3 -I -c "
import json; p='$RT/stub-state/world.json'; w=json.load(open(p)); w['vcns'][0]['freeformTags']['env']='dev'; json.dump(w,open(p,'w'))"
  local b a line
  b=$("$HERE/env/snapshot.sh" relay)
  line=$(CIC_DEMO_TAG=$3 CIC_DEMO_TAG_TO=$4 "$HERE/env/drive.sh" "$REL" relay "$2" | grep '^RESULT')
  a=$("$HERE/env/snapshot.sh" relay)
  local http code lb wb la wa verdict
  http=$(echo "$line" | j "d['http']"); code=$(echo "$line" | j "d['answer'].get('error',{}).get('code') or d['answer'].get('state')")
  lb=$(echo "$b" | grep -o 'ledger=[0-9a-f]*'); la=$(echo "$a" | grep -o 'ledger=[0-9a-f]*')
  wb=$(echo "$b" | grep -o 'provider_writes=[0-9]*'); wa=$(echo "$a" | grep -o 'provider_writes=[0-9]*')
  if [ "$5" = ok ]; then [ "$http" = 200 ] && [ "$code" = COMPLETED ] && verdict=PASS || verdict=FAIL
  else [ "$http" != 200 ] && [ "$lb" = "$la" ] && [ "$wb" = "$wa" ] && [ "$wb" = provider_writes=0 ] && verdict=PASS || verdict=FAIL; fi
  printf '%s\t%s\thttp=%s\t%s\t%s->%s\t%s->%s\n' "$1" "$verdict" "$http" "$code" "$lb" "$la" "$wb" "$wa"
}
case_ control-recovery          recover-vcn                    env prod ok
case_ expired-approval-in-window recover-vcn-expired-in-window  env prod no
case_ writer-only-signer        recover-vcn-writer-signs       env prod no
case_ observed-not-host-read    recover-vcn-handbuilt-observed env prod no
case_ stale-revision            recover-vcn-stale-revision     env prod no
case_ marker-change             recover-vcn                    cic_approval forged no
case_ create-only-path          recover-vcn                    nonexistent_tag x no
