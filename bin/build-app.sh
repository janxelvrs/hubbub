#!/bin/bash
# Baut build/Mumbl.app. Eine feste Signatur ist wichtig: Mit Ad-hoc-Signatur
# verlangt macOS die Bedienungshilfen-Freigabe nach jedem Build neu.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Apple Development}"
APP=build/Mumbl.app

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Mumbl" "$APP/Contents/MacOS/Mumbl"
strip -x "$APP/Contents/MacOS/Mumbl"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --entitlements Resources/Mumbl.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
du -sh "$APP"
