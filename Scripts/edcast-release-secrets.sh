#!/bin/bash
# Set the release secrets. Usage: edcast-release-secrets.sh <id.p12> [<AuthKey_ID.p8> <issuer-id>]
set -euo pipefail

P12="${1:?usage: edcast-release-secrets.sh <DeveloperID.p12> [<AuthKey_KEYID.p8> <issuer-id>]}"
P8="${2:-}" ISSUER="${3:-}"
REPO="edkranz/edcast"
[ -f "$P12" ] || { echo "✗ $P12 does not exist" >&2 && exit 1; }
if [ -n "$P8" ] && { [ ! -f "$P8" ] || [ -z "$ISSUER" ]; }; then
    echo "✗ pass an existing .p8 together with its issuer ID" >&2 && exit 1
fi

IDENTITY="Developer ID Application: Edward Kranz (G7M3U84J7A)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

read -rsp "▸ Password $(basename "$P12") was exported with: " P12_PASSWORD
echo
export P12_PASSWORD
pkcs12() { openssl pkcs12 -in "$P12" -passin env:P12_PASSWORD "$@" 2>/dev/null; }
{ pkcs12 -nocerts -nodes || pkcs12 -nocerts -nodes -legacy; } > "$WORK/key.pem" || true
if ! grep -q "PRIVATE KEY" "$WORK/key.pem"; then
    echo "✗ $(basename "$P12") has no private key, or the password is wrong." >&2
    echo "  Export it from Keychain Access › My Certificates (FORK.md)." >&2
    exit 1
fi
# Keychain Access exports a key row without its certificate, so the public half comes from here.
security find-certificate -c "$IDENTITY" -p > "$WORK/cert.pem" ||
    { echo "✗ '$IDENTITY' is not in your keychain" >&2 && exit 1; }
if [ "$(openssl x509 -in "$WORK/cert.pem" -noout -pubkey)" != "$(openssl pkey -in "$WORK/key.pem" -pubout)" ]; then
    echo "✗ the private key in $(basename "$P12") is not the key of '$IDENTITY'" >&2
    exit 1
fi
# SHA-1/3DES, which every `security import` reads; OpenSSL's newer defaults are not guaranteed to be.
openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$IDENTITY" \
    -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
    -passout env:P12_PASSWORD -out "$WORK/identity.p12"

echo "▸ Creating the release environment (deploys from main only)"
gh api -X PUT "repos/$REPO/environments/release" --input - > /dev/null <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
gh api "repos/$REPO/environments/release/deployment-branch-policies" --jq '.branch_policies[].name' |
    grep -Fxq main ||
    gh api -X POST "repos/$REPO/environments/release/deployment-branch-policies" -f name=main > /dev/null

set_secret() { gh secret set "$1" --env release --repo "$REPO"; }

base64 -i "$WORK/identity.p12" | set_secret DEVELOPER_ID_P12_BASE64
printf '%s' "$P12_PASSWORD" | set_secret DEVELOPER_ID_P12_PASSWORD
if [ -n "$P8" ]; then
    KEY_ID="$(basename "$P8" .p8)" KEY_ID="${KEY_ID#AuthKey_}"
    base64 -i "$P8" | set_secret NOTARY_KEY_P8_BASE64
    printf '%s' "$KEY_ID" | set_secret NOTARY_KEY_ID
    printf '%s' "$ISSUER" | set_secret NOTARY_ISSUER_ID
fi
security find-generic-password -s "Edcast update signing key" -a edcast -w | set_secret UPDATE_SIGNING_KEY
echo "✓ release secrets set on $REPO"
