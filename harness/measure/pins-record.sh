#!/usr/bin/env bash
# Writes the record of what a run used, in three separate groups: the components that RUN, the tools that EXPORT or WRITE configuration
# and release material, and the actual WASM artefact with its manifest and profile. Everything is read from the pinned trees and from the
# release of the run; nothing is typed in.
#   pins-record.sh <release-name>   > record.md
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/env/_lib.sh"
eval "RELAY_TREE=$RELAY_TREE; ORACLE_TREE=$ORACLE_TREE; ORACLE_WASM=$ORACLE_WASM"
REL=$RT/rel/${1:?release name}
j() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$REL/release.json" "$1"; }
blob() { git -C "$1" rev-parse "HEAD:$2"; }
echo "# Run record"
echo
echo "## 1. Components that run"
echo "| component | pin |"; echo "|---|---|"
echo "| CIC_Relay (private, local branch) | \`$(git -C "$RELAY_TREE" rev-parse HEAD)\` |"
echo "| relay binary (built from that tree, trimpath, CGO off) | sha256 \`$(cat "$RT/bin/relay.sha256")\` |"
echo "| Oracle module (private, local branch) | \`$(git -C "$ORACLE_TREE" rev-parse HEAD)\` |"
echo "| Go builder image | \`$GO_IMAGE\` |"
echo "| Vault image (dev, in memory, TLS) | \`$VAULT_IMAGE\` id \`$(docker image inspect "$VAULT_IMAGE" --format '{{.Id}}')\` |"
echo
echo "## 2. Tools that export or write configuration and release material (all in the Relay tree above)"
echo "| tool | git blob |"; echo "|---|---|"
for f in cmd/relay/demo_config_export_test.go cmd/relay/demo_release_test.go cmd/relay/m1_release_test.go cmd/relay/module_admission_fixture_test.go; do
  echo "| \`$f\` | \`$(blob "$RELAY_TREE" "$f")\` |"
done
echo "| demo scripts (this directory) | \`$(cat "$HERE"/env/*.sh "$HERE"/measure/*.sh "$HERE"/PINS.env | sha256sum | cut -d' ' -f1)\` (sha256 of env/*.sh, measure/*.sh, PINS.env) |"
echo "| export manifest (config file digests) | \`$(sha256sum "$RT/tpl/export-manifest.json" | cut -d' ' -f1)\` |"
echo
echo "## 3. The WASM artefact that is executed"
echo "| item | value |"; echo "|---|---|"
echo "| local WASM artefact (NOT the signed \`module/module.wasm\`; that file is not replaced) | \`$ORACLE_WASM\` sha256 \`$(sha256sum "$ORACLE_WASM" | cut -d' ' -f1)\` |"
echo "| the committed signed \`module/module.wasm\` in the Oracle tree | sha256 \`$(git -C "$ORACLE_TREE" show HEAD:module/module.wasm | sha256sum | cut -d' ' -f1)\` (differs: the committed artefact predates the v0 operations) |"
echo "| wasm digest in the release | \`$(j wasm_sha256)\` |"
echo "| manifest digest (derived manifest: the project's abi/capability blocks, digest fields of the local WASM) | \`$(j manifest_sha256)\` |"
echo "| ABI profile digest | \`$(j profile_digest)\` |"
echo "| trust bundle pin of this run | \`$(j trust_bundle_pin)\` |"
echo "| realization context pin | \`$(j realization_pin)\` |"
echo "| module signer / profile signer / approver / writer key ids (run-time keys) | \`$(j module_signer_key_id)\` / \`$(j profile_signer_key_id)\` / \`$(j approver_key_id)\` / \`$(j writer_key_id)\` |"
