#!/bin/bash
# Builds the universal app and both release zips into ./dist.
#   ./scripts/build.sh [version]        needs Xcode and XcodeGen (brew install xcodegen)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-}"
rm -rf dist && mkdir -p dist
xcodegen generate --quiet
xcodebuild -project Mensola.xcodeproj -scheme Mensola -configuration Release -derivedDataPath build -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO ${VERSION:+MARKETING_VERSION="$VERSION"} -quiet build
APP=dist/Mensola.app
ditto build/Build/Products/Release/Mensola.app "$APP"
# Ad-hoc unless MENSOLA_SIGN names a certificate (scripts/install.sh does that for this Mac only).
SIGN="${MENSOLA_SIGN:--}"; STAMP=(); [ "$SIGN" = - ] || STAMP=(--timestamp)
codesign --force --options runtime --entitlements Resources/Mensola.entitlements ${STAMP[@]+"${STAMP[@]}"} --sign "$SIGN" "$APP"
codesign --verify --deep --strict "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q apple-events || { echo "The apple-events entitlement is missing"; exit 1; }
[ "$(lipo -archs "$APP/Contents/MacOS/Mensola" | tr ' ' '\n' | sort | xargs)" = "arm64 x86_64" ] || { echo "Not a universal build"; exit 1; }
ditto -c -k --keepParent "$APP" dist/Mensola-arm64.zip
cp dist/Mensola-arm64.zip dist/Mensola-x64.zip   # the same universal app, so update.sh works on both
echo "Mensola $(defaults read "$PWD/$APP/Contents/Info" CFBundleShortVersionString): $(du -h dist/Mensola-arm64.zip | cut -f1 | xargs)"
