#!/bin/bash
# The factory's merge gate, run by the build worker and by edcast-checks.yml. README.md
# Usage: check.sh [all | lint | build | test [TinycastTests/Suite …]]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

DERIVED=build/factory
RESULT="$DERIVED/tests.xcresult"
LOG="$DERIVED/xcodebuild.log"
mkdir -p "$DERIVED"

xcode() {
    xcodebuild "$1" -project Tinycast.xcodeproj -scheme Tinycast \
        -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$DERIVED" \
        CODE_SIGN_IDENTITY=- "${@:2}" > "$LOG" 2>&1
}

errors() {
    grep -E '(error|fatal error):' "$LOG" | sort -u | head -n 40 || true
    grep -Eq '(error|fatal error):' "$LOG" || tail -n 40 "$LOG"
}

lint() {
    echo "▸ Lint"
    local log="$DERIVED/lint.log"
    if ! ./Scripts/lint.sh > "$log" 2>&1; then
        grep -v ': warning:' "$log" | tail -n 60
        return 1
    fi
    # A committed project that differs from project.yml hides a file or a build phase from review.
    cp Tinycast.xcodeproj/project.pbxproj "$DERIVED/committed.pbxproj"
    xcodegen generate --quiet || return 1
    if ! cmp -s Tinycast.xcodeproj/project.pbxproj "$DERIVED/committed.pbxproj"; then
        echo "✗ Tinycast.xcodeproj was stale. It is regenerated now; commit it."
        return 1
    fi
    echo "✓ Lint"
}

build() {
    echo "▸ Debug build"
    xcode build || { errors; return 1; }
    echo "✓ Debug build"
}

tests() {
    echo "▸ Tests"
    local only=() status=0 summary
    for name in "$@"; do only+=("-only-testing:$name"); done
    # A rerun needs a fresh path: xcodebuild refuses to write over an existing bundle.
    if [ -e "$RESULT" ]; then rm -rf "$RESULT"; fi
    xcode test -resultBundlePath "$RESULT" ${only[@]+"${only[@]}"} || status=$?
    summary="$(xcrun xcresulttool get test-results summary --path "$RESULT" --compact 2>/dev/null)"
    if [ -z "$summary" ] || [ "$(jq '.totalTestCount // 0' <<< "$summary")" = 0 ]; then
        errors
        echo "✗ No test ran"
        return 1
    fi
    jq -r '"\(.passedTests) passed, \(.failedTests) failed, \(.skippedTests) skipped"' <<< "$summary"
    if [ "$status" -ne 0 ]; then
        jq -r '.testFailures[]? | "✗ \(.testIdentifierString // .testName): \(.failureText)"' <<< "$summary" | head -n 60
        return 1
    fi
    echo "✓ Tests"
}

case "${1:-all}" in
    all)
        failed=0
        lint || failed=1
        tests || failed=1
        exit "$failed"
        ;;
    lint) lint ;;
    build) build ;;
    test) tests "${@:2}" ;;
    *) echo "Usage: check.sh [all | lint | build | test [TinycastTests/Suite …]]" >&2; exit 2 ;;
esac
