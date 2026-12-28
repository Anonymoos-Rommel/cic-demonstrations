# CentralInfraCore — Reproducible Technology Demonstrations

This repository provides independently reproducible technology demonstration baselines for the CentralInfraCore (CIC) ecosystem.

Each baseline identifies exact source revisions, build environments, execution procedures, verification results, and known limitations.

The purpose is not merely to demonstrate that a system works, but to enable external engineers to reproduce and challenge its technical claims.

**This is not a CIC release repository.** Nothing here is an official CIC release, a production acceptance or a statement that a complete infrastructure-management proof of concept exists.

## Start here (the first two minutes)

**The most recent demonstration is [Baseline 03 — 2026-12-28: the v0 run on a real Oracle Cloud Infrastructure account](baselines/03-2026-12-28-real-oci-v0/BASELINE-03.md).** On real OCI, the CIC adopted and observed an existing VCN, created a Subnet and a private VM, recovered an outside drift on the VM, refused to delete the Subnet while the VM existed, and deleted both. The re-creation bound the Subnet but **not** the second VM, and the final cleanup was done by the owner outside the CIC. It is a *documented developer run*, not something you can re-run without the owner's tenancy, and it **found two real blockers** and ends with an INCOMPLETE Instance verdict; read its limits first.

If you want something you can **run yourself**, the synthetic baselines 04 – 07 reproduce from a clean checkout with one command (about 15 minutes, no key or token):

```
git clone https://github.com/CentralInfraCore/cic-demonstrations.git
cd cic-demonstrations/harness
./reproduce.sh relation5        # or: pinned4 | relation4 | f04
```

## All demonstrations on `main`

| # | Date | What it is | Provider | Can you reproduce it? | Status |
|---|---|---|---|---|---|
| [03](baselines/03-2026-12-28-real-oci-v0/BASELINE-03.md) | 2026-12-28 | **v0 on real OCI**: VCN adoption and observation, Subnet and Instance create, outside drift and authorised recovery, dependents refusal, delete; re-create only partly bound | **real OCI** | **No** (needs the owner's tenancy, identity and Vault); the pins and the measured steps are documented | Developer run. Two blockers found, one fix not yet re-measured on a real run. Instance verdict INCOMPLETE |
| [07](baselines/07-2026-12-22-synthetic-f04/BASELINE-07.md) | 2026-12-22 | `f04`: the F-04 dependents-evidence mechanism (regression of the 13 scenarios) | synthetic | **Yes**: `harness/reproduce.sh f04` | Developer reproduction PASS (2026-12-28) |
| [02](baselines/02-2026-12-22-synthetic-f04o/BASELINE-02.md) | 2026-12-22 | `f04o`: the F-04 Oracle integration, with the dependents reads declared by the module | synthetic | **Not yet packaged**: pins and measurements are documented, no one-command reproduction | Developer measurement |
| [06](baselines/06-2026-12-21-synthetic-relation5/BASELINE-06.md) | 2026-12-21 | `relation5`: the fixes of the independent review (F-01 … F-06) | synthetic | **Yes**: `harness/reproduce.sh relation5` | Developer reproduction PASS (2026-12-28) |
| [05](baselines/05-2026-12-21-synthetic-relation4/BASELINE-05.md) | 2026-12-21 | `relation4`: closed to the head of the review branch, with the Instance → Subnet relation | synthetic | **Yes**: `harness/reproduce.sh relation4` | Developer reproduction PASS (2026-12-28) |
| [04](baselines/04-2026-12-21-synthetic-pinned4/BASELINE-04.md) | 2026-12-21 | `pinned4`: the first synthetic baseline with three objects (VCN, Subnet, Instance) | synthetic | **Yes**: `harness/reproduce.sh pinned4` | Developer reproduction PASS (2026-12-28); the recorded logs come from a clean run, not from the original |
| [01](baselines/01-2026-11-30/BASELINE-01.md) | 2026-11-30 | Authenticated WASM execution and the Engine evaluator boundary (fixture-based) | fixtures | **Yes**: see [REPRODUCE.md](REPRODUCE.md) | Frozen. Developer reproduction PASS |

**No baseline has been reproduced by anyone outside the CIC developers yet.** The numbering is the order in which the baselines were recorded here, not their chronology (04 – 07 were recorded after 02 and 03). Every demonstration states its own limits; read them before the results. The status of each is in its own document and in [VALIDATION-STATUS.md](VALIDATION-STATUS.md) (Baseline 01).

**Not a release, not a production acceptance, and not a statement that a complete infrastructure-management proof of concept exists.**

## Baseline 01 — November 30, 2026 (details)

Authenticated WASM execution, cryptographic artifact admission, controlled execution boundaries, and deterministic semantic evaluation.

- Three pinned repositories
- Reproducible build and execution procedure
- Positive and negative acceptance tests
- No production credentials required
- Documented evidence and limitations

| Repository | Pinned commit | Tag |
|---|---|---|
| [CentralInfraCore/CIC_Relay](https://github.com/CentralInfraCore/CIC_Relay) | `2db0cbb2898ee07163f16094340eef0f3cba355e` | `baseline-01-2026-11-30` |
| [CentralInfraCore/cic-module-oracle-cloud](https://github.com/CentralInfraCore/cic-module-oracle-cloud) | `6f59c5efa02f589cba5fb94655a4ab7352105d52` | `baseline-01-2026-11-30` |
| [CentralInfraCore/cic-primitive-engine](https://github.com/CentralInfraCore/cic-primitive-engine) | `1501043eb15921de6fdf9c7d9a15d493e5fb1531` | `baseline-01-2026-11-30` |

What the baseline demonstrates, in the documented test environment: the authenticated execution infrastructure, the producer-to-consumer integration (the module's real release producer feeding the Relay's real admission, two releases accepted and ten refused with their named codes) and the Engine evaluator boundary (the real evaluator binary, driven by the Relay's client, returns the pinned verdict for every untampered differential vector and refuses malformed requests with named codes).

**Status:** technology demonstration baseline. Not a production release or a complete infrastructure management proof of concept.

External independent reproduction is pending. See [VALIDATION-STATUS.md](VALIDATION-STATUS.md).

## More documents

1. [`harness/README.md`](harness/README.md) — what `reproduce.sh` does step by step, what "equal" means, and what is not reproducible (the executed WASM modules are recorded local builds).
2. [REPRODUCE.md](REPRODUCE.md) and [`baselines/01-2026-11-30/REPORT.md`](baselines/01-2026-11-30/REPORT.md) — how to run Baseline 01, and the developers' own run for comparison.
3. [DIGESTS.md](DIGESTS.md) — which digests cover which artifact (originals and translations are kept apart).
4. [LICENSING.md](LICENSING.md).

## How this repository is organised

- **`main` is the collection.** Each demonstration appears on `main` as its own directory, `baselines/<NN>-<date>-<short-name>/`, in the state in which it was recorded. Its own `BASELINE-<NN>.md` states the pins, what was measured, the explicit limits and the status. `main` receives a demonstration only when it is recorded; it is not a development line.
- **The branches are the development lines.** Work on a demonstration continues on a branch named `baseline/<NN>-<date>-<short-name>`, with its own isolated history. A branch can be ahead of what `main` shows; `main` does not follow it commit by commit, and the branches are deliberately not listed here, so this file does not go stale. List them with:
  ```
  git ls-remote --heads https://github.com/CentralInfraCore/cic-demonstrations.git 'baseline/*'
  ```
- **A directory contains no source code.** Pins name exact revisions of the other repositories; a `SHA256SUMS` covers the directory.
- **Each demonstration is authoritative for itself.** Its status (developer run, independent reproduction), its limits and its date are in its own document. Read the limits before the results.
- **Nothing here is a release, a production acceptance, or a statement that a complete infrastructure-management proof of concept exists.** A demonstration that touches a real cloud says so in its own document and states what was and was not measured.
- A recorded directory on `main` is not rewritten; a correction is a new commit that says what it corrects.

## What is deliberately not here

Internal review material and security finding material is not published in this repository.
