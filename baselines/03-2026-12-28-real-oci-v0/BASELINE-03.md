# CIC Technology Demonstration Baseline 03 — v0 real OCI run

Run date: 2026-12-28. Real Oracle Cloud Infrastructure (region eu-frankfurt-1, a dedicated test compartment), one VCN, one Subnet, one private VM. This is a demonstration baseline, **not a release, not a production acceptance, and not a complete infrastructure-management proof of concept**. The Instance verdict is INCOMPLETE by an accepted, documented limit.

## Pins
| Element | Value |
|---|---|
| CentralInfraCore/CIC_Relay, code that ran the write phase | `d98f1b3ab5d7bd504a31c555990fbd1133c5a7ee` (an ancestor of the merge below; the later commits of PR #345 changed only the host response limit, formatting and doc comments) |
| CIC_Relay `main` after PR #345 | `4d4985175639c72fbbfedf02ad0b46f348f39a74` (post-merge CI green) |
| Relay binary | sha256 `61c67fc75e0a7ed86b6bb9f81c5600e761d4335453e2444eb647ec17b954efec` (identical to Baseline 02: the PR changed tests and one script only) |
| Instance parameters (micro shape) | sha256 `15e501ca6c1d024e9d303b290672422562158f402ae48fdf72337cf887a5bcd0` |
| Combined v0 registry trust policy | sha256 `5de8a19953f37ac80143f6f3c2d66d75d8186412629a110d267167e500f778d0` |
| Signed `-src2027` schemas (cic-schema-registry PRs #171, #172) | `368e82598fca673b96c50b3ed1ddb3caab4a2093fcc9e8ffb5af436dd32bcddf`, `2b71c0af4e0ac8dc3f541050ceeb69956b803530803004b6d168cd6213920f07`, `4c3763b60be79fdfd9e91506bc7f47d98760f569b4a9250e421e41c3a620ea90` |
| Signed correspondences (2027 chain; **not published**, digests only) | network-space `82ffb215bf155176812da3b033cd717627635e7fa9d66742deb6d0cb7b2b66d5`, subnet `a50e47fedcf713a9fb6b4be423a717f8f9f483d523a41be7348c455d784ac045`, compute-resource `de6e525050c19f73e33669a4605a79c50fbe7374a2484126c39bbd14517c11cd` |

The evidence of the run is kept in an encrypted local store and is **not part of this repository**.

## What was measured on the real provider
| Step | Result |
|---|---|
| Observation and adoption of the existing VCN | ADOPTED; verdict CONFORMANT; offline `evidence VERIFIED`, `acceptance ACCEPTED`, `full_acceptance ACCEPTED` on the real schema, correspondence, policy and primitives release |
| `create_subnet` | COMPLETED, bound |
| `create_instance`, Ampere A1.Flex | provider HTTP 500, state UNCERTAIN; a read check showed no instance existed |
| `create_instance`, Always Free micro shape | COMPLETED, bound, no public IP |
| External drift (owner set a tag) and authorized recovery `update_instance` | recovered; confirmed by a provider read |
| `delete_subnet` while the Instance existed | **refused**, HTTP 422 `DEPENDENTS_PRESENT`, no provider write |
| `delete_instance`, `delete_subnet` and close | REQUESTED → RELEASED |
| Re-create subnet | COMPLETED, bound |
| Re-create instance | created at the provider, **not bound** (see blocker 2) |

Provider writes: 8 of a budget of 10. Final cleanup was done by the owner through the provider CLI (the second instance was not bound, so the CIC could not delete it). Final provider state: no instance, no subnet, no boot volume; the VCN unchanged.

## Blockers found by the real run
1. Ampere A1.Flex create returned HTTP 500 (capacity suspected; the response body is not visible). The Always Free micro shape worked. Cause not established.
2. `max_response_bytes: 4096` in the host policy was too small for a real `list_instances`: terminated instances stay listed for hours (5203 bytes), so the CIC observation failed with `RESPONSE_TOO_LARGE` and left a live instance unbound. A fix (a 65536-byte limit for a real run) is in `main` (PR #345); **it has not been measured on a real run**.

## Explicit limits (not removed)
- The Instance verdict stays INCOMPLETE: `cpu_cores`, `memory_mb`, `disk_gb` and `spot` are marked unprovable in the correspondence.
- The offline chain verification of the Subnet and of the Instance was **not produced** (only the VCN chain was verified offline).
- The cleanup of the second cycle did not go through the CIC; it used a provider-CLI fallback outside the Decision–Approval–Execute chain.
- Intent and approval signers, the manifest signer, the module-signing chain and the Oracle WASM runtime trust are the accepted PoC (synthetic) ones; nothing was loosened and there was no automatic fallback to synthetic trust for the schemas and policy.
- Egress is limited by the relay host pin and blocked ranges only; no host-firewall narrowing.
- The primitives release check is repeatable in `Current` mode only until 2026-12-31 13:22 UTC.
- No independent external reproduction has happened, and the run cannot be reproduced without the owner's tenancy, identity and Vault.

## Status
Developer run: done and cleaned up. Independent external reproduction: not applicable / pending.
