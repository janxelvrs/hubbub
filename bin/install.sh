#!/bin/bash
# Builds Mumbl, replaces /Applications/Mumbl.app and restarts it.
set -euo pipefail
cd "$(dirname "$0")/.."

bin/build-app.sh
pkill -x Mumbl || true
while pgrep -x Mumbl >/dev/null; do sleep 0.2; done
rm -rf /Applications/Mumbl.app
# Move instead of copy: two apps with the same identifier confuse macOS.
mv build/Mumbl.app /Applications/Mumbl.app
open /Applications/Mumbl.app
