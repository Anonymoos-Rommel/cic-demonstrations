# CIC Technology Demonstration Baseline 04 - pinned4 - the first synthetic baseline with three objects

Recorded: 2026-12-21 (reproduction written 2026-12-28). Measurement scope: **synthetic provider only** (a local provider simulator and a throw-away dev Vault). This is a demonstration baseline, **not a release, not a production acceptance, not a real-cloud result, and not a complete infrastructure-management proof of concept**. The Instance verdict is INCOMPLETE by an accepted, documented limit.

**What it is.** The first synthetic demonstration baseline that drives three objects (VCN, Subnet, Instance) through one relay against a provider simulator: observation, drift made outside the relay, authorised recovery, adoption, lifecycle, and the negative controls. Every chain is verified offline by an independent verifier.

## Pins
| Element | Value |
|---|---|
| CentralInfraCore/CIC_Relay | `92006be579b375bdd2967154782f2ff6a0f9a254` |
| CentralInfraCore/cic-module-oracle-cloud | `35a3d3d44db9a971bd40cf2756b40d76ae9a0c48` |
| CentralInfraCore/cic-schema-registry | `194c9cd0ebd315bbdb8b4520bcad0b6d8a598f83` |
| CentralInfraCore/cic-primitive-engine (evaluator `cic-primitive-eval`) | `91c412d`, rebuilt bit-identically: sha256 `16089aba96fd69741b93f014008d6bc97d4646e239fba8c75b3def47f81c9eef` |
| Executed WASM artefact | `harness/artifacts/oracle-module-e34.wasm`, sha256 `aa0de1b7689b9a7bb7a488f0d31ded784a9faa04b28f1064851955a638010a0d` (a local TinyGo build of the pinned Oracle commit; see the limits) |
| Relay binary built from the pinned tree (`-trimpath`, CGO off) | sha256 `08a3b7ee59a2506d07ebc25be4e9c423bf8e69e610f138ff94f6d4b0fb63a07a` |
| Go image | `golang@sha256:18ca4da30c300da23df0aa5a8e4c2bd2d1bffdebdd157069347b9460a121273a` (evaluator build: `golang@sha256:957952ae74dc010608717144399a59a2c6e82ea03d63be1c7ff6577c5a135f93`) |
| Vault image | `hashicorp/vault:2.0.3` |

All commits are on GitHub. The pinned Relay and registry commits are ancestors of the default branches; the Oracle module commit is reachable on GitHub and is fetched by commit.

## Reproduce it (from nothing)
Needs `git`, `docker` (usable by the current user), `python3`, `openssl`, network access, a Linux host with `XDG_RUNTIME_DIR`. No key, token or credential. About 15 minutes.
```
git clone https://github.com/CentralInfraCore/cic-demonstrations.git
cd cic-demonstrations/harness
./reproduce.sh pinned4 ./work-pinned4
```
`harness/README.md` lists every step the script takes. In short: it clones the four pinned repositories at the pinned commits, rebuilds the evaluator and **stops unless its sha256 is the pinned one**, checks the WASM artefact's sha256, warms the Go module cache, starts the isolated network and the throw-away Vault, writes this run's own release, runs the 12 measurements below in this order (each limited to 1300 s) and compares every log with the recorded one.

**Expected final line:** `REPRODUCTION: PASS (pinned4)`, with `steps ok: 12, not ok: 0` and a `compare=EQUAL` for every step in `<work-dir>/out/SUMMARY.txt`. A line `relay binary sha256 equals the recorded one` appears before the measurements. Any other result is a failure of the reproduction and should be reported with `<work-dir>/out/`.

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
| 13 recovery-gate | gate closed: no Decision is issued (ledger and package count unchanged, `provider_writes=0`, provider reads 1 -> 2); the verifier rejects: `recovery-gate-verifier-rejected PASS` |

## What "equal" means
Every run makes its own keys, so long hashes, chain identifiers, timestamps and paths are masked. Numbers are **not** masked: every count, PASS tally, HTTP code and exit line is compared. See `harness/compare.py`.

## Result of the reproduction from a clean checkout (2026-12-28)
The developers' original pinned4 run did not keep per-step logs. The twelve recorded logs in `harness/expected/pinned4/` are therefore the output of a **clean-checkout reproduction** (2026-12-28), checked before they were recorded against the claims of the original baseline document (nine of nine chains ACCEPTED, three provider writes, `kind-negative` 17 of 17, lifecycle 14 of 14, adoption lifecycle 11 of 11, boot-volume controls 1 + 1 + 8). A second clean-checkout run compared EQUAL to them. For this baseline the comparison therefore shows that the result is **stable**, not that it equals an independent earlier record.

See `harness/expected/pinned4/` and, for the run of 2026-12-28, the table below.

| Item | Result |
|---|---|
| Evaluator rebuild | bit-identical, sha256 `16089aba…` |
| Relay binary of the pinned tree | sha256 equals the recorded one |
| Steps | 12 of 12 exit 0 and compare EQUAL |
| Final line | `REPRODUCTION: PASS (pinned4)` |

## Differences from the later baselines
- The scenario has 12 measurements; `relation-controls` (the Instance -> Subnet relation) does not exist yet.
- The Instance schema is the **unreleased working copy** of the registry at the pinned commit (there is no released Instance schema file); it is re-signed synthetically for the run. The pinned commit contains it, so the run does not depend on a local working copy.
- Mutation testing of the new code at the time of the baseline: 16 mutants, 15 valid ones killed, 1 equivalent, 0 invalid (developers' measurement, not part of the reproduction).

## Explicit limits (not removed)
- **Synthetic provider.** Nothing here is a statement about a real cloud. A real-cloud run is Baseline 03.
- The Instance verdict is INCOMPLETE (`spot` and `network_interfaces` are not provable from the provider answer by the correspondence); it was not changed to CONFORMANT.
- **The executed WASM is not the module's committed, signed `module/module.wasm`** (that file predates the v0 operations and was not replaced). The executed artefact is a local build; TinyGo output is not byte-reproducible, so the artefact is shipped with its sha256 and its executed (canonical) identity is what the relay admits. The builder image of the recorded builds is a local image that is not published, so the rebuild is not part of the reproduction.
- Signing keys of the run are run-time synthetic keys, not a CIC trust anchor. The Vault is a throw-away dev instance.
- The Instance schema release and the independent time evidence of the v0 runs are not part of this baseline; there is no independent external review of the baseline and **no independent external reproduction** yet. The reproduction above was made by the developers.
- `python:3.11` (the provider simulator) is pinned by tag, not by digest.
