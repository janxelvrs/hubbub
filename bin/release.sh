#!/bin/bash
# Builds a signed and notarized disk image for distribution. Publishes nothing.
# Setup and next steps: docs/RELEASING.md
# SKIP_NOTARIZE=1 builds the image without sending it to Apple.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
DMG="build/Hubbub-$VERSION.dmg"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

swift test
SIGN_IDENTITY="Developer ID Application" bin/build-app.sh

mv build/Hubbub.app "$STAGING/Hubbub.app"
ln -s /Applications "$STAGING/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname Hubbub -srcfolder "$STAGING" -format UDZO "$DMG"
codesign --sign "Developer ID Application" --timestamp "$DMG"

if [ -z "${SKIP_NOTARIZE:-}" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "${NOTARY_PROFILE:-hubbub}" --wait
    xcrun stapler staple "$DMG"
    spctl --assess --type open --context context:primary-signature "$DMG"
fi

# The signed list of updates that installed copies read. Contains only this version.
FEED="$STAGING/feed"
mkdir "$FEED"
cp "$DMG" "$FEED/"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast \
    --download-url-prefix "https://github.com/janxelvrs/hubbub/releases/download/v$VERSION/" \
    --link https://github.com/janxelvrs/hubbub/releases -o build/appcast.xml "$FEED"

echo "$DMG"
shasum -a 256 "$DMG"
