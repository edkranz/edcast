#!/bin/bash
# Write the issue, and optionally its PR, to build/factory/ for a Claude worker. README.md
# Usage: brief.sh <issue> [pr]. Needs GH_TOKEN, GH_REPO and FACTORY_OWNER.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

ISSUE="${1:?usage: brief.sh <issue> [pr]}"
PR="${2:-}"
[[ "$ISSUE" =~ ^[0-9]+$ && "$PR" =~ ^[0-9]*$ ]] || { echo "Numbers only" >&2; exit 1; }
OUT=build/factory
mkdir -p "$OUT/images"

# The repository is public: anyone may comment, so only the owner's words and the factory's own are kept.
thread() {
    gh api "repos/$GH_REPO/issues/$1" --jq '"# \(.title)\n\n\(.body // "")"'
    gh api --paginate "repos/$GH_REPO/issues/$1/comments" | jq -r --arg owner "$FACTORY_OWNER" '
        .[] | select(.user.login == $owner or .user.login == "github-actions[bot]")
        | "\n---\n\(.user.login), \(.created_at):\n\n\(.body)"'
}

thread "$ISSUE" > "$OUT/issue.md"
if [ -n "$PR" ]; then thread "$PR" > "$OUT/pr.md"; fi

# A pasted screenshot is an attachment URL, which the worker cannot fetch itself.
count=0
while IFS= read -r url; do
    count=$((count + 1))
    file="$OUT/images/$count"
    curl -fsSL --max-time 60 --max-filesize 20000000 -o "$file" "$url" || { echo "Skipped attachment $count"; continue; }
    case "$(file -b --mime-type "$file")" in
        image/png) mv "$file" "$file.png" ;;
        image/jpeg) mv "$file" "$file.jpg" ;;
        image/gif) mv "$file" "$file.gif" ;;
        image/webp) mv "$file" "$file.webp" ;;
        *) rm "$file" ;;
    esac
done < <(grep -Eo 'https://github\.com/user-attachments/assets/[0-9a-f-]+' "$OUT/issue.md" | awk '!seen[$0]++' | head -n 6)

echo "Brief: $(wc -l < "$OUT/issue.md" | tr -d ' ') lines, $(find "$OUT/images" -type f | wc -l | tr -d ' ') images"
