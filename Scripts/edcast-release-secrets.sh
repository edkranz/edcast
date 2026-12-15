#!/bin/bash
# Set the release secrets. Usage: edcast-release-secrets.sh <id.p12> <AuthKey_ID.p8> <issuer-id>
set -euo pipefail

P12="${1:?usage: edcast-release-secrets.sh <DeveloperID.p12> <AuthKey_KEYID.p8> <issuer-id>}"
P8="${2:?}" ISSUER="${3:?}"
REPO="edkranz/edcast"
KEY_ID="$(basename "$P8" .p8)" KEY_ID="${KEY_ID#AuthKey_}"
[ -f "$P12" ] && [ -f "$P8" ] || { echo "✗ both files must exist" >&2 && exit 1; }

echo "▸ Creating the release environment (deploys from main only)"
gh api -X PUT "repos/$REPO/environments/release" --input - > /dev/null <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
gh api "repos/$REPO/environments/release/deployment-branch-policies" --jq '.branch_policies[].name' |
    grep -Fxq main ||
    gh api -X POST "repos/$REPO/environments/release/deployment-branch-policies" -f name=main > /dev/null

set_secret() { gh secret set "$1" --env release --repo "$REPO"; }

base64 -i "$P12" | set_secret DEVELOPER_ID_P12_BASE64
echo "▸ Type the password you exported $(basename "$P12") with:"
set_secret DEVELOPER_ID_P12_PASSWORD
base64 -i "$P8" | set_secret NOTARY_KEY_P8_BASE64
printf '%s' "$KEY_ID" | set_secret NOTARY_KEY_ID
printf '%s' "$ISSUER" | set_secret NOTARY_ISSUER_ID
security find-generic-password -s "Edcast update signing key" -a edcast -w | set_secret UPDATE_SIGNING_KEY
echo "✓ release secrets set on $REPO"
