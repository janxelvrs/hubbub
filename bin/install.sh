#!/bin/bash
# Baut Mumbl, ersetzt /Applications/Mumbl.app und startet es neu.
set -euo pipefail
cd "$(dirname "$0")/.."

bin/build-app.sh
pkill -x Mumbl || true
while pgrep -x Mumbl >/dev/null; do sleep 0.2; done
rm -rf /Applications/Mumbl.app
# Verschieben statt kopieren: Zwei Apps mit derselben Kennung verwirren macOS.
mv build/Mumbl.app /Applications/Mumbl.app
open /Applications/Mumbl.app
