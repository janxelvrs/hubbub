#!/bin/bash
# Builds Hubbub, replaces /Applications/Hubbub.app and restarts it.
set -euo pipefail
cd "$(dirname "$0")/.."

bin/build-app.sh
pkill -x Hubbub || true
while pgrep -x Hubbub >/dev/null; do sleep 0.2; done
rm -rf /Applications/Hubbub.app
# Move instead of copy: two apps with the same identifier confuse macOS.
mv build/Hubbub.app /Applications/Hubbub.app
open /Applications/Hubbub.app
