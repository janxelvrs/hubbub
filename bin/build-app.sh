#!/bin/bash
# Builds build/Hubbub.app. A stable signature matters: with an ad-hoc signature,
# macOS asks for the Accessibility permission again after every build.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Hubbub.app
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY=-
    if security find-identity -v -p codesigning | grep -q '"Apple Development'; then
        SIGN_IDENTITY="Apple Development"
    else
        echo "No Apple Development certificate found, signing ad hoc."
    fi
fi

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/Hubbub" "$APP/Contents/MacOS/Hubbub"
strip -x "$APP/Contents/MacOS/Hubbub"
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
# Only sandboxed apps need these services.
rm -rf "$APP"/Contents/Frameworks/Sparkle.framework/{XPCServices,Versions/B/XPCServices}
# Compile-time files, not needed in the app.
rm -rf "$APP"/Contents/Frameworks/Sparkle.framework/{Headers,PrivateHeaders,Modules,Versions/B/Headers,Versions/B/PrivateHeaders,Versions/B/Modules}
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp .build/checkouts/FluidAudio/LICENSE "$APP/Contents/Resources/LICENSE-FluidAudio.txt"
cp .build/checkouts/FluidAudio/ThirdPartyLicenses/fastcluster-LICENSE.md "$APP/Contents/Resources/LICENSE-fastcluster.txt"
cp .build/checkouts/Sparkle/LICENSE "$APP/Contents/Resources/LICENSE-Sparkle.txt"

# Notarization requires a secure timestamp, which only works with a real certificate.
TIMESTAMP=--timestamp=none
case "$SIGN_IDENTITY" in "Developer ID"*) TIMESTAMP=--timestamp ;; esac
# Without a certificate, the hardened runtime would refuse to load Sparkle.
RUNTIME="--options runtime"
[ "$SIGN_IDENTITY" = - ] && RUNTIME=
sign() { codesign --force $RUNTIME $TIMESTAMP --sign "$SIGN_IDENTITY" "$@"; }
# From the inside out.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --entitlements Resources/Hubbub.entitlements "$APP"
codesign --verify --deep --strict "$APP"
du -sh "$APP"
