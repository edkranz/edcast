#!/bin/bash
# Build Edcast with the Developer ID, then install and open it. Usage: edcast-install.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

IDENTITY="${EDCAST_SIGNING_IDENTITY:-Developer ID Application: Edward Kranz (G7M3U84J7A)}"
TEAM="${IDENTITY##*(}" TEAM="${TEAM%)}"
DERIVED="build/DerivedData-install"
TARGET="/Applications/Edcast.app"

xcode="$(find -E /Applications -maxdepth 1 -type d -regex '.*/Xcode(_27(\.[0-9]+)*|-beta)?\.app' |
    while read -r app; do
        DEVELOPER_DIR="$app/Contents/Developer" xcodebuild -version 2>/dev/null | grep -Eq '^Xcode 27' && echo "$app"
    done | sort -V | tail -n1)"
if [ -z "$xcode" ]; then
    echo "✗ Edcast needs Xcode 27; install it from the App Store or developer.apple.com/download." >&2
    exit 1
fi
export DEVELOPER_DIR="$xcode/Contents/Developer"

if ! security find-identity -v -p codesigning | grep -Fq "\"$IDENTITY\""; then
    echo "✗ '$IDENTITY' is not in your keychain." >&2
    exit 1
fi

VERSION="${1:-$(gh release view --repo edkranz/edcast --json tagName --jq '.tagName | ltrimstr("v")' 2>/dev/null ||
    sed -n 's/^.*MARKETING_VERSION = \(.*\);/\1/p' Tinycast.xcodeproj/project.pbxproj | sort -V | tail -n1)}"
BUILD="$(date +%Y%m%d%H%M)"

echo "▸ Building Edcast $VERSION with $(xcodebuild -version | head -n1)…"
xcodebuild -project Tinycast.xcodeproj -scheme Tinycast -configuration Release \
    -derivedDataPath "$DERIVED" -quiet \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM" \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    build

APP="$DERIVED/Build/Products/Release/Edcast.app"
./Scripts/edcast-verify-signature.sh "$APP"

if pgrep -xq Edcast; then
    echo "▸ Quitting the running Edcast…"
    osascript -e 'quit app id "au.kranz.edcast"' 2>/dev/null || killall Edcast 2>/dev/null || true
    while pgrep -xq Edcast; do sleep 0.2; done
fi

echo "▸ Installing $TARGET"
rm -rf "$TARGET"
ditto "$APP" "$TARGET"
codesign --verify --deep --strict "$TARGET"
open "$TARGET"
echo "✓ Edcast $VERSION installed and running"
