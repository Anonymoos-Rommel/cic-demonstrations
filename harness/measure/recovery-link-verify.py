#!/usr/bin/env python3
"""Offline check of the links of one recovery: the DRIFT evidence, the Decision, the Approval, the execution and the state after.

usage: recovery-link-verify.py <rundir> <drift-name> <update-name> <post-name>      (names as recovery.sh writes them)

It reads only files a run left behind; it uses no relay and no provider. It establishes LINKS between records; it does not judge, and it
does not repeat the verifications whose verdicts it reports (the chains' independent verifier, the update package's verifier). A link that
does not hold is printed as BROKEN and the exit status is 1. The Engine's semantic verdict and the verifier's full acceptance stay separate
claims: both are printed, neither stands for the other. The check does NOT require that a DRIFT precedes an update: it is run on the
recoveries that have such evidence, and says "no link" for a recovery that has none.
"""
import glob
import hashlib
import json
import os
import sys

run, drift, upd, post = sys.argv[1:5]
ok = True


def say(name, good, detail=""):
    global ok
    ok = ok and good
    print("%-62s %s %s" % (name, "LINK" if good else "BROKEN", detail))


def load(path):
    with open(path) as f:
        return json.load(f)


def bodies(chain_dir):
    """The response-body digests of the provider reads one chain's interactions record."""
    out = set()
    for entries in load(os.path.join(chain_dir, "package", "interactions.json")).values():
        for e in entries or []:
            if isinstance(e, dict) and e.get("response_body_sha256"):
                out.add(e["response_body_sha256"])
    return out


def sha(path):
    with open(path, "rb") as f:
        return "sha256:" + hashlib.sha256(f.read()).hexdigest()


def verdict(name):
    return open(os.path.join(run, name + ".verdict")).read().strip()


pk = [p for p in glob.glob(os.path.join(run, "state/packages/update-[0-9a-f]*")) if "attempt" not in p][0]
rec = load(os.path.join(pk, "record.json"))
dec = load(os.path.join(pk, "decision.json"))
observed = {}
for p in glob.glob(os.path.join(run, "state/packages/observed/*.json")):
    r = load(p)
    observed.setdefault(r["observed_digest"], []).append(r)

print("DRIFT evidence :", verdict(drift).split("|", 1)[1].strip())
print("after evidence :", verdict(post).split("|", 1)[1].strip())
before = observed.get(dec["observe_digest"], [])
say("Decision.observe_digest is the projection of a read the host made", bool(before), "(%d record)" % len(before))
if before:
    b = before[0]
    drift_bodies = bodies(os.path.join(run, drift))
    say("that read's response body is the body the DRIFT chain recorded", b["response_body_sha256"] in drift_bodies)
    say("Decision.etag is that read's revision", dec["etag"] == b["revision"])
    say("the write's If-Match is that revision", rec["if_match"] == b["revision"])
    say("Decision target is the object and binding of that read", dec["target"]["resource_id"] == b["resource_id"] and dec["target"]["binding_digest"] == b["binding_digest"])
    say("Decision names the contract of that projection", dec["member_contract_digest"] == b["member_contract_digest"] == rec["member_contract_digest"])
payload = load(os.path.join(pk, "approval.json"))["payload"]
payload = json.loads(payload) if isinstance(payload, str) else payload
say("the Approval names the Decision, the record names both", payload.get("decision_digest") == rec["decision_digest"] and os.path.basename(pk) == "update-" + rec["approval_digest"].split(":")[1])
say("sent body is the body the record's digest names", sha(os.path.join(pk, "sent_body.bin")) == rec["request_body_sha256"])
after = [r for rs in observed.values() for r in rs if r["revision"] != rec["if_match"]]
post_bodies = bodies(os.path.join(run, post))
say("a read after the write exists and the after-chain recorded its body", any(r["response_body_sha256"] in post_bodies for r in after))
say("the state after differs from the state the DRIFT chain recorded", bool(post_bodies) and not (post_bodies & bodies(os.path.join(run, drift))))
sys.exit(0 if ok else 1)
