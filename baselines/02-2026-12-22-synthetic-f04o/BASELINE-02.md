# CIC Technology Demonstration Baseline 02 — synthetic F-04 Oracle integration (f04o)

Frozen: 2026-12-22. Measurement scope: **synthetic provider only**. This is a demonstration baseline, not a release, not a production acceptance, and not a real-cloud result. Baseline 01 is unchanged and is not re-run here.

## Pins
| Element | Value |
|---|---|
| CentralInfraCore/CIC_Relay (PR #328, code state) | `e4f384efb235153be4e16eae0de744880b8912f7` (publicly reachable on `main`) |
| Relay binary | sha256 `61c67fc75e0a7ed86b6bb9f81c5600e761d4335453e2444eb647ec17b954efec` |
| CentralInfraCore/cic-module-oracle-cloud (PR #64) | `88f8f105c8b5a9096ae608f657f154d67f58a145` |
| Run directory (outside any repository) | 10845 files; sha256 of the sha256 list `6802c619c440a65fa25eee5cd6a708203f14d8051a49535cd2276a38b889417f` |

The module WASM used is a local build and is not bit-reproducible; the executed module identity equals the earlier one (the module code is unchanged, only the declared profile changed).

## What was measured
- 13 earlier acceptance measurements, all exit 0, verdicts equal to the previous `f04` baseline except three discussed differences (the dependents refusal is now produced by the provider read, `DEPENDENTS_PRESENT`, instead of the ledger).
- New: `dependents-controls` 18/18 PASS on a running relay (VCN, subnet and instance), every negative case refused with **zero provider writes**.
- New: `dependents-offline` 6/6 PASS: the three pinned delete packages (VCN, subnet, instance) are offline ACCEPTED, with the dependents evidence checked.
- Regression: local `go test ./...` 73 packages ok, `go vet` clean; every required CI gate green on the pull request.
- One harness defect is kept in the record (first `recovery` run failed on a default of the offline checker; fixed and re-run, both logs retained).

## Explicit limits (not removed)
- **The provider is synthetic. No real OCI operation is measured here** (that is Baseline 03).
- The VCN case sees only subnets (no gateways, non-default route tables / security lists, DHCP options, NSGs, DRG). The dependents evidence is valid at the moment of the read; a dependency created between the read and the DELETE is not excluded.
- The 13 older measurements use world files without private IPs or volume attachments, so the provider reports "no dependents" where the objects are in fact related; they are regression measurements, not F-04 evidence.
- No merge, release, certificate issuance, IAM change or real-cloud operation is part of this baseline.
- No independent external reproduction has happened.

## Status
Developer measurement: done. Independent external reproduction: pending.
