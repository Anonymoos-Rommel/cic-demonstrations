"""One object, named by every artefact of a run: the signed material, the adoption's Decision and ledger entry, the provider call and the
recorded evidence. Compares identifiers read from those artefacts; it verifies no signature and decides nothing about conformance.
usage: identity.py <release-dir> <run-out-dir>"""
import json, pathlib, sys

rel, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
release = json.loads((rel / "release.json").read_text())
R, S, B = release["vcn_resource_id"], release["vcn_scope_id"], release["vcn_binding_digest"]
state = out / "run/run/state"
ledger = [json.loads(l) for l in (state / "ledger/approvals.ledger").read_text().splitlines() if l.strip()]
adopted = [e for e in ledger if e["state"] == "ADOPTED"]
decision = json.loads(next((state / "packages").glob("adoption-*/decision.json")).read_text())
request = json.loads((rel / "request.json").read_text())["payload"]
calls = [json.loads(l) for l in (out / "provider-calls.jsonl").read_text().splitlines()]
pkg = out / "run/package"
evidence_text = "".join(p.read_text(errors="ignore") for p in [pkg / "interactions.json"] + sorted((pkg / "objects").iterdir()))
rows = [
    ("release names", R, S, B),
    ("signed material (workflow input)", request["requested_resource_id"], request["scope_id"], request["binding"]["binding_digest"]),
    ("adoption Decision", decision.get("resource_id"), decision.get("scope_id"), decision.get("binding_digest")),
    ("ledger entry (ADOPTED)", adopted[-1]["object"].replace("obj|", "") if adopted else None,
     adopted[-1]["target"].split("@")[1].split("/")[0] if adopted else None, None),
    ("provider call of the observation", calls[-1]["path"].rsplit("/", 1)[-1] if calls else None, None, None),
    ("recorded evidence contains", R if R in evidence_text else "ABSENT", S if S in evidence_text else "ABSENT", B if B in evidence_text else "ABSENT"),
]
ok = True
for name, r, s, b in rows:
    good = (r in (R, None) and s in (S, None) and b in (B, None)) and any(v for v in (r, s, b))
    ok &= good
    print("%-36s resource=%s scope=%s binding=%s %s" % (name, "=" if r == R else r, "=" if s == S else s, ("=" if b == B else b), "ok" if good else "MISMATCH"))
print("single provider call for the observation:", len([c for c in calls if c["path"].endswith(R)]) == 1)
print("IDENTITY:", "ONE OBJECT" if ok else "MISMATCH")
sys.exit(0 if ok else 1)
