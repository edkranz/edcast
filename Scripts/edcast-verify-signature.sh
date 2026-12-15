#!/bin/bash
# Upstream's verify-signature.sh, minus its iCloud asserts: Edcast ships without iCloud. FORK.md
set -uo pipefail

APP="${1:?usage: edcast-verify-signature.sh <path-to-.app>}"
OUTPUT="$("$(dirname "$0")/verify-signature.sh" "$APP" 2>&1)"
echo "$OUTPUT"
FAILURES="$(grep '^✗' <<< "$OUTPUT" |
    grep -vE 'no embedded provisioning profile|iCloud container is not|iCloud is not set to Production|push is not set to production')"
if [ -n "$FAILURES" ]; then
    echo "::error::$(basename "$APP") fails a signature check that is not about iCloud" >&2
    exit 1
fi
echo "✓ $(basename "$APP") is notarizable and its prompts are entitled (iCloud left out)"
