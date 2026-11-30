#!/bin/bash
# Builds Rooibos (release) and installs it to /Applications/Rooibos.app. Doesn't launch it.
#
# Signs with your Apple Development certificate when you have one (or ROOIBOS_SIGN_IDENTITY), so macOS keeps
# the Accessibility approval across rebuilds. Without one it signs ad hoc, and you allow Accessibility again
# after each install.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"

swift build -c release
bin="$(swift build -c release --show-bin-path)"

app="$repo/.build/Rooibos.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Rooibos" "$app/Contents/MacOS/Rooibos"
cp "$repo/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$repo/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
# The packages' resources (KeyboardShortcuts' strings), where Bundle.module looks in an app.
for bundle in "$bin"/*.bundle; do cp -R "$bundle" "$app/Contents/Resources/"; done

identity="${ROOIBOS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -n 1)}"
if [ -z "$identity" ]; then
	echo "No Apple Development certificate; signing ad hoc." >&2
	identity="-"
fi
codesign --force --deep --sign "$identity" "$app"

if pgrep -xq Rooibos; then
	echo "Rooibos is running; quit it, then run this again to install." >&2
	exit 1
fi
rm -rf /Applications/Rooibos.app
cp -R "$app" /Applications/Rooibos.app
echo "Installed /Applications/Rooibos.app"
