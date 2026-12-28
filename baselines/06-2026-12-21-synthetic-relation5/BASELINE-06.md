# CIC Technology Demonstration Baseline 06 - relation5 - with the fixes of the independent review (F-01 .. F-06)

Recorded: 2026-12-21 (reproduction written 2026-12-28). Measurement scope: **synthetic provider only** (a local provider simulator and a throw-away dev Vault). This is a demonstration baseline, **not a release, not a production acceptance, not a real-cloud result, and not a complete infrastructure-management proof of concept**. The Instance verdict is INCOMPLETE by an accepted, documented limit.

**What it is.** relation4 with the fixes of the independent review: each finding reproduced first, then fixed, with a control per fix.

## Pins
| Element | Value |
|---|---|
| CentralInfraCore/CIC_Relay | `949818ffcf21c108651c5e12335a2b657671ac83` |
| CentralInfraCore/cic-module-oracle-cloud | `5644888d6ade77919096b09c3b66119c0cea0fdd` |
| CentralInfraCore/cic-schema-registry | `a30faf60fcfc717c80873a89b666c7ad49ddeaf7` |
| CentralInfraCore/cic-primitive-engine (evaluator `cic-primitive-eval`) | `91c412d`, rebuilt bit-identically: sha256 `16089aba96fd69741b93f014008d6bc97d4646e239fba8c75b3def47f81c9eef` |
| Executed WASM artefact | `harness/artifacts/oracle-module-e135.wasm`, sha256 `3b8bd8f9a9b1cbac287c4e150a1a2d30885ddf5c831e82b9a191be4fee0f389f` (a local TinyGo build of the pinned Oracle commit; see the limits) |
| Relay binary built from the pinned tree (`-trimpath`, CGO off) | sha256 `b43fe51a13f6f912b5afc6b30828d8fd0a4bf20f0d5ab8ad9d7ee5a23e23383d` |
| Go image | `golang@sha256:18ca4da30c300da23df0aa5a8e4c2bd2d1bffdebdd157069347b9460a121273a` (evaluator build: `golang@sha256:957952ae74dc010608717144399a59a2c6e82ea03d63be1c7ff6577c5a135f93`) |
| Vault image | `hashicorp/vault:2.0.3` |

All commits are on GitHub. The pinned Relay and registry commits are ancestors of the default branches; the Oracle module commit is reachable on GitHub and is fetched by commit.

## Reproduce it (from nothing)
Needs `git`, `docker` (usable by the current user), `python3`, `openssl`, network access, a Linux host with `XDG_RUNTIME_DIR`. No key, token or credential. About 15 minutes.
```
git clone https://github.com/CentralInfraCore/cic-demonstrations.git
cd cic-demonstrations/harness
./reproduce.sh relation5 ./work-relation5
```
`harness/README.md` lists every step the script takes. In short: it clones the four pinned repositories at the pinned commits, rebuilds the evaluator and **stops unless its sha256 is the pinned one**, checks the WASM artefact's sha256, warms the Go module cache, starts the isolated network and the throw-away Vault, writes this run's own release, runs the 13 measurements below in this order (each limited to 1300 s) and compares every log with the recorded one.

**Expected final line:** `REPRODUCTION: PASS (relation5)`, with `steps ok: 13, not ok: 0` and a `compare=EQUAL` for every step in `<work-dir>/out/SUMMARY.txt`. A line `relay binary sha256 equals the recorded one` appears before the measurements. Any other result is a failure of the reproduction and should be reported with `<work-dir>/out/`.

## Expected result of each step
| Step | What the log must show |
|---|---|
| 01 three-objects | VCN and Subnet CONFORMANT, Instance INCOMPLETE; an outside drift makes all three DRIFT; one authorised recovery per object (3 completed); re-observation CONFORMANT / CONFORMANT / INCOMPLETE; every chain `full_acceptance: ACCEPTED`; 3 provider writes; the 3 update packages are accepted offline |
| 02 kind-recovery subnet | DRIFT -> authorised recovery -> CONFORMANT again, fully accepted; the update package is accepted offline; 1 provider write |
| 03 kind-recovery instance | DRIFT -> authorised recovery -> INCOMPLETE again, fully accepted; 1 provider write |
| 04 boot-volume-controls | 1 positive control (boot size 50 in the answer), 1 size drift (DRIFT, size 100), 8 negative controls: all INCOMPLETE, no boot size in the answer, evidence VERIFIED, acceptance ACCEPTED |
| 05 kind-negative | `PASS 17 of 17`: subnet and instance controls and the negative cases (drifts, defined tags refused with HTTP 400, other or missing parent INCOMPLETE) |
| 06 recovery | VCN DRIFT -> recovery; the LINK checks hold (the sent body is the recorded digest, a read after the write exists, the state after differs from the DRIFT chain's); 1 provider write |
| 07 lifecycle | 14 PASS, 0 FAIL (first delete of a VCN or Subnet refused with HTTP 422, re-create of all three kinds 200); 9 provider writes |
| 08 adoption-lifecycle | 11 PASS, 0 FAIL (adoption of the three kinds, parent deletes refused, deletes and closes); 3 provider writes |
| 09 packages-verify | the delete and adoption packages are ACCEPTED offline under their own policies |
| 10 semantic-negative | control plus the semantic negatives (other object, binding digest or key, intent projection, evidence digest, schema, correspondence): every case PASS |
| 11 recovery-negative | control recovery plus the negatives (expired approval, writer-only signer 403 `APPROVER_ROLE_MISSING`, observed-not-host-read 422, stale revision 422, marker change, create-only path): every case PASS, `provider_writes=0->0`, ledger unchanged |
| 12 relation-controls | `PASS 3 of 3`: expected subnet -> RELATION_CONFORMANT, `full_acceptance` ACCEPTED; another adopted subnet -> RELATION_DRIFT, NOT_ACCEPTED; nothing held -> RELATION_NOT_VERIFIED, NOT_ACCEPTED; the Instance verdict is INCOMPLETE in all three |
| 13 recovery-gate | gate closed: no Decision is issued (ledger and package count unchanged, `provider_writes=0`, provider reads 1 -> 2); the verifier rejects: `recovery-gate-verifier-rejected PASS` |

## What "equal" means
Every run makes its own keys, so long hashes, chain identifiers, timestamps and paths are masked. Numbers are **not** masked: every count, PASS tally, HTTP code and exit line is compared. See `harness/compare.py`.

## Result of the reproduction from a clean checkout (2026-12-28)
`harness/expected/relation5/` holds the developers' recorded logs of their own run (2026-12-21), one per step.

See `harness/expected/relation5/` and, for the run of 2026-12-28, the table below.

| Item | Result |
|---|---|
| Evaluator rebuild | bit-identical, sha256 `16089aba…` |
| Relay binary of the pinned tree | sha256 equals the recorded one |
| Steps | 13 of 13 exit 0 and compare EQUAL |
| Final line | `REPRODUCTION: PASS (relation5)` |

## The review findings
| Finding | Result | Control |
|---|---|---|
| F-06 | reproduced, fixed (`o1verify`) | the relation of one or of two different kinds loads; two for the same kind are refused |
| F-05 | reproduced (8 instead of 7), fixed (`hostsign`) | the position is the one before the read |
| F-03 | reproduced (200 plus a package against an unchanged provider), fixed | a host read after the write gives 200; a read before the write, an unchanged provider or another revision is refused; update evidence for VCN, Subnet and Instance is HTTP 200 on a live relay |
| F-02 | reproduced on the relation4 evidence, fixed (`o1verify`) | the relation claim is ESTABLISHED only with an established effective config; the NOT_ESTABLISHED branch is measured by a unit test, not repeated in the live run |
| F-01 | reproduced (4 of 5 rows), fixed in the module | raw A plus verified B gives B; raw A with no, ambiguous, paged or missing evidence gives no subnet id |
| F-04 | **measured, not fixed here** | the ledger protects only the recorded parent; the dependents pin does not close on a missing list; the module produces no dependents read (fixed later: see the `f04` baseline) |

## Explicit limits (not removed)
- **Synthetic provider.** Nothing here is a statement about a real cloud. A real-cloud run is Baseline 03.
- The Instance verdict is INCOMPLETE (`spot` and `network_interfaces` are not provable from the provider answer by the correspondence); it was not changed to CONFORMANT.
- **The executed WASM is not the module's committed, signed `module/module.wasm`** (that file predates the v0 operations and was not replaced). The executed artefact is a local build; TinyGo output is not byte-reproducible, so the artefact is shipped with its sha256 and its executed (canonical) identity is what the relay admits. The builder image of the recorded builds is a local image that is not published, so the rebuild is not part of the reproduction.
- Signing keys of the run are run-time synthetic keys, not a CIC trust anchor. The Vault is a throw-away dev instance.
- The Instance schema release and the independent time evidence of the v0 runs are not part of this baseline; there is no independent external review of the baseline and **no independent external reproduction** yet. The reproduction above was made by the developers.
- `python:3.11` (the provider simulator) is pinned by tag, not by digest.
