# CIC Technology Demonstration Baseline 05 - relation4 - closed to the head of the review branch

Recorded: 2026-12-21 (reproduction written 2026-12-28). Measurement scope: **synthetic provider only** (a local provider simulator and a throw-away dev Vault). This is a demonstration baseline, **not a release, not a production acceptance, not a real-cloud result, and not a complete infrastructure-management proof of concept**. The Instance verdict is INCOMPLETE by an accepted, documented limit.

**What it is.** pinned4 closed to the exact head of the review branch (Relay PR #321, registry PR #170, Oracle module PR #63), with the Instance -> Subnet relation measured (`relation-controls`) and every result bound to the pinned commits.

## Pins
| Element | Value |
|---|---|
| CentralInfraCore/CIC_Relay | `b64b6a2325e59a9c71ef69eaa7cc2b3546e94ce6` |
| CentralInfraCore/cic-module-oracle-cloud | `e508c9e94183793d15a6c6f060be9e512672adea` |
| CentralInfraCore/cic-schema-registry | `a30faf60fcfc717c80873a89b666c7ad49ddeaf7` |
| CentralInfraCore/cic-primitive-engine (evaluator `cic-primitive-eval`) | `91c412d`, rebuilt bit-identically: sha256 `16089aba96fd69741b93f014008d6bc97d4646e239fba8c75b3def47f81c9eef` |
| Executed WASM artefact | `harness/artifacts/oracle-module-e34.wasm`, sha256 `aa0de1b7689b9a7bb7a488f0d31ded784a9faa04b28f1064851955a638010a0d` (a local TinyGo build of the pinned Oracle commit; see the limits) |
| Relay binary built from the pinned tree (`-trimpath`, CGO off) | sha256 `3484775991c861aa83b0cbe17a42d87f8d43997e478d35ad46fcae3985b8c111` |
| Go image | `golang@sha256:18ca4da30c300da23df0aa5a8e4c2bd2d1bffdebdd157069347b9460a121273a` (evaluator build: `golang@sha256:957952ae74dc010608717144399a59a2c6e82ea03d63be1c7ff6577c5a135f93`) |
| Vault image | `hashicorp/vault:2.0.3` |

All commits are on GitHub. The pinned Relay and registry commits are ancestors of the default branches; the Oracle module commit is reachable on GitHub and is fetched by commit.

## Reproduce it (from nothing)
Needs `git`, `docker` (usable by the current user), `python3`, `openssl`, network access, a Linux host with `XDG_RUNTIME_DIR`. No key, token or credential. About 15 minutes.
```
git clone https://github.com/CentralInfraCore/cic-demonstrations.git
cd cic-demonstrations/harness
./reproduce.sh relation4 ./work-relation4
```
`harness/README.md` lists every step the script takes. In short: it clones the four pinned repositories at the pinned commits, rebuilds the evaluator and **stops unless its sha256 is the pinned one**, checks the WASM artefact's sha256, warms the Go module cache, starts the isolated network and the throw-away Vault, writes this run's own release, runs the 13 measurements below in this order (each limited to 1300 s) and compares every log with the recorded one.

**Expected final line:** `REPRODUCTION: PASS (relation4)`, with `steps ok: 13, not ok: 0` and a `compare=EQUAL` for every step in `<work-dir>/out/SUMMARY.txt`. A line `relay binary sha256 equals the recorded one` appears before the measurements. Any other result is a failure of the reproduction and should be reported with `<work-dir>/out/`.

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
`harness/expected/relation4/` holds the developers' recorded logs of their own run (2026-12-21), one per step.

See `harness/expected/relation4/` and, for the run of 2026-12-28, the table below.

| Item | Result |
|---|---|
| Evaluator rebuild | bit-identical, sha256 `16089aba…` |
| Relay binary of the pinned tree | sha256 equals the recorded one |
| Steps | 13 of 13 exit 0 and compare EQUAL |
| Final line | `REPRODUCTION: PASS (relation4)` |

## Differences from the other baselines
- This is the state before the fixes of the independent review (findings F-01 .. F-06); `relation5` is the state after them. The recorded logs of the two differ in four lines, in steps 04 and 05: three boot-volume negative cases (`neg-listing-continues`, `neg-volume-id-with-a-path`, `neg-volume-not-found`) and `instance-zone-changed` end with `full_acceptance` ACCEPTED (`yes`) here and NOT_ACCEPTED (`no`) in `relation5`. The cause was not analysed for this document.
- The executed WASM artefact is `oracle-module-e34.wasm`, built from Oracle commit `35a3d3d`; the pinned Oracle commit `e508c9e` differs from it only in comments and one whitespace alignment in `module/*.go`.

## Explicit limits (not removed)
- **Synthetic provider.** Nothing here is a statement about a real cloud. A real-cloud run is Baseline 03.
- The Instance verdict is INCOMPLETE (`spot` and `network_interfaces` are not provable from the provider answer by the correspondence); it was not changed to CONFORMANT.
- **The executed WASM is not the module's committed, signed `module/module.wasm`** (that file predates the v0 operations and was not replaced). The executed artefact is a local build; TinyGo output is not byte-reproducible, so the artefact is shipped with its sha256 and its executed (canonical) identity is what the relay admits. The builder image of the recorded builds is a local image that is not published, so the rebuild is not part of the reproduction.
- Signing keys of the run are run-time synthetic keys, not a CIC trust anchor. The Vault is a throw-away dev instance.
- The Instance schema release and the independent time evidence of the v0 runs are not part of this baseline; there is no independent external review of the baseline and **no independent external reproduction** yet. The reproduction above was made by the developers.
- `python:3.11` (the provider simulator) is pinned by tag, not by digest.
