#!/usr/bin/env bash
# Variants of the workflow input that must not end in a verified conformance of the adopted object: another object observed, a different
# binding, a different intent (the evidence of the authored document) and a different correspondence. Each runs on a fresh relay and
# provider after the adoption. PASS = the relay refused, or the answer is not CONFORMANT, or the offline verifier does not accept; the
# control (the unchanged input) must end CONFORMANT and fully accepted.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
REL=${1:-good}; RESULT=$HERE/measure/semantic-negative.result.tsv; : > "$RESULT"
W=$RT/variants; rm -rf "${W:?}"; mkdir -p "$W"
python3 -I - "$RT/rel/$REL/request.json" "$W" <<'PY'
import base64, copy, json, sys
req = json.load(open(sys.argv[1])); w = sys.argv[2]
def put(name, r): json.dump(r, open("%s/%s.json" % (w, name), "w"))
def edit_b64(r, key, old, new):
    t = base64.b64decode(r["payload"][key]).decode()
    assert old in t, (key, old)
    r["payload"][key] = base64.b64encode(t.replace(old, new, 1).encode()).decode()
put("control", req)
r = copy.deepcopy(req); r["payload"]["requested_resource_id"] = "ocid1.vcn.oc1.eu-frankfurt-1.othervcn0000002"; put("other-object-requested", r)
r = copy.deepcopy(req); o = "ocid1.vcn.oc1.eu-frankfurt-1.othervcn0000002"; r["payload"]["requested_resource_id"] = o; r["payload"]["binding"]["resource_id"] = o; put("other-object-and-binding-resource", r)
r = copy.deepcopy(req); d = r["payload"]["binding"]["binding_digest"]; r["payload"]["binding"]["binding_digest"] = d[:-1] + ("0" if d[-1] != "0" else "1"); put("different-binding-digest", r)
r = copy.deepcopy(req); r["payload"]["binding"]["key_id"] = r["payload"]["binding"]["key_id"] + "x"; put("different-binding-key", r)
r = copy.deepcopy(req); edit_b64(r, "object_projection_b64", "10.0.0.0/16", "10.7.0.0/16"); put("different-intent-projection", r)
r = copy.deepcopy(req); edit_b64(r, "evidence_b64", "output_digest\":\"sha256:2", "output_digest\":\"sha256:3"); put("different-intent-evidence-digest", r)
r = copy.deepcopy(req); edit_b64(r, "schema_b64", "NetworkSpaceOracleCloud", "NetworkSpaceOtherCloud"); put("different-intent-schema", r)
r = copy.deepcopy(req); edit_b64(r, "correspondence_b64", "target: dnsLabel", "target: dnsLabelX"); put("different-correspondence", r)
PY
ONE=$(python3 -I -c "
import json,sys; w=json.load(open('$HERE/provider-sim/world-initial.json')); o=dict(w['vcns'][0]); o['id']='ocid1.vcn.oc1.eu-frankfurt-1.othervcn0000002'; o['displayName']='other-vcn'; w['vcns'].append(o); json.dump(w, open('$W/world-two.json','w'))"; echo $W/world-two.json)
for v in control other-object-requested other-object-and-binding-resource different-binding-digest different-binding-key different-intent-projection different-intent-evidence-digest different-intent-schema different-correspondence; do
  "$HERE/env/fresh.sh" "$REL" "$ONE"
  "$HERE/env/drive.sh" "$REL" relay adopt-vcn >/dev/null
  line=$("$HERE/env/drive.sh" "$REL" relay set "$W/$v.json" || true)
  reads=$(grep -c 'vcns/' "$RT/stub-log/calls.jsonl" || true)
  python3 -I -c "
import json,sys; l=sys.argv[1].replace('RESULT ','',1); d=json.loads(l) if l.strip() else {'http':'none','answer':{}}; open('$W/$v.resp','w').write(json.dumps(d['answer'])); print(d['http'])" "$line" > "$W/$v.http"
  rm -rf "${W:?}/out-$v"
  chk=$("$HERE/env/collect.sh" "$REL" relay "$W/out-$v" "$W/$v.resp" 2>&1 | tail -1 | cut -c1-200 || true)
  http=$(cat "$W/$v.http")
  conf=no; grep -q '"CONFORMANT"' "$W/$v.resp" && conf=yes
  acc=no; [[ "$chk" == *"full_acceptance: ACCEPTED"* ]] && acc=yes
  if [ "$v" = control ]; then [ "$http" = 200 ] && [ $conf = yes ] && [ $acc = yes ] && verdict=PASS || verdict=FAIL
  else { [ $conf = yes ] && [ $acc = yes ]; } && verdict=FAIL || verdict=PASS; fi
  err=$(python3 -I -c "
import json; a=json.load(open('$W/$v.resp')); e=a.get('error') or {}; print(e.get('code','') if isinstance(e,dict) else e)" 2>/dev/null || true)
  printf '%s\t%s\thttp=%s\terror=%s\tconformant_in_answer=%s\tfull_acceptance=%s\tprovider_reads=%s\n' "$v" "$verdict" "$http" "$err" "$conf" "$acc" "$reads" | tee -a "$RESULT"
done
