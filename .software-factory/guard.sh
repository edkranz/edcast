#!/bin/bash
# Print the paths between two commits that only the owner may change; print nothing when there are none. README.md
# Usage: guard.sh <base> <head>
set -euo pipefail
BASE="${1:?usage: guard.sh <base> <head>}" HEAD_SHA="${2:?usage: guard.sh <base> <head>}"

# Everything the release job runs while it holds the signing secrets, and what makes an update trusted.
git diff --name-only --no-renames "$BASE" "$HEAD_SHA" -- \
    .github .software-factory Scripts ':(exclude)Scripts/raycast-runtime' project.yml Config \
    ':(glob)**/*.entitlements' ':(glob)**/Info.plist' \
    ':(glob)Tinycast/Features/Updates/**'
