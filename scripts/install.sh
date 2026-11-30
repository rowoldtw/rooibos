#!/bin/bash
# Builds Rooibos (scripts/build.sh) and installs it to /Applications/Rooibos.app. Doesn't launch it.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
"$repo/scripts/build.sh"

if pgrep -xq Rooibos; then
	echo "Rooibos is running; quit it, then run this again to install." >&2
	exit 1
fi
rm -rf /Applications/Rooibos.app
cp -R "$repo/.build/Rooibos.app" /Applications/Rooibos.app
echo "Installed /Applications/Rooibos.app"
