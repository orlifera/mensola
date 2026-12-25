#!/bin/bash
# Installs or updates Mensola from the latest GitHub release.
#   ./scripts/update.sh            (or: MENSOLA_REPO=owner/name ./scripts/update.sh)
set -euo pipefail
REPO="${MENSOLA_REPO:-orlifera/mensola}"
[ "$(uname -s)" = Darwin ] || { echo "This script is for macOS."; exit 1; }
ARCH=$([ "$(uname -m)" = arm64 ] && echo arm64 || echo x64)
ZIP="Mensola-$ARCH.zip"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

echo "Downloading the latest $ZIP from $REPO…"
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  gh release download --repo "$REPO" --pattern "$ZIP" --dir "$TMP"     # works for private repos too
else
  curl -fsSL -o "$TMP/$ZIP" "https://github.com/$REPO/releases/latest/download/$ZIP" \
    || { echo "Download failed. If the repository is private, install the GitHub CLI and run: gh auth login"; exit 1; }
fi
ditto -x -k "$TMP/$ZIP" "$TMP/app"
[ -d "$TMP/app/Mensola.app" ] || { echo "The download did not contain Mensola.app"; exit 1; }

DEST="/Applications/Mensola.app"
[ ! -d "$DEST" ] && [ -d "$HOME/Applications/Mensola.app" ] && DEST="$HOME/Applications/Mensola.app"
OLD=$(defaults read "$DEST/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo none)

pkill -x Mensola 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x Mensola >/dev/null || break; sleep 0.5; done
[ -d "$DEST" ] && mv "$DEST" "$TMP/previous.app"
ditto "$TMP/app/Mensola.app" "$DEST" || { [ -d "$TMP/previous.app" ] && mv "$TMP/previous.app" "$DEST"; echo "Could not write to $DEST"; exit 1; }
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true   # skip the first-open warning for your own build
open "$DEST"
echo "Mensola: $OLD → $(defaults read "$DEST/Contents/Info" CFBundleShortVersionString)"
