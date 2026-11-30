#!/bin/bash
# Builds Rooibos (release) into .build/Rooibos.app. Used by install.sh and by the release workflow.
#
# ROOIBOS_VERSION: the version to stamp in (else Info.plist's). ROOIBOS_UNIVERSAL=1: for Apple silicon and Intel
# both. Signs with your Apple Development certificate when you have one (or ROOIBOS_SIGN_IDENTITY), so macOS
# keeps the Accessibility approval across rebuilds; without one it signs ad hoc.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"

arches=()
[ "${ROOIBOS_UNIVERSAL:-}" = 1 ] && arches=(--arch arm64 --arch x86_64)
swift build -c release ${arches[@]+"${arches[@]}"}
bin="$(swift build -c release ${arches[@]+"${arches[@]}"} --show-bin-path)"

app="$repo/.build/Rooibos.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Rooibos" "$app/Contents/MacOS/Rooibos"
cp "$repo/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$repo/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
# The packages' resources (KeyboardShortcuts' strings), where Bundle.module looks in an app.
for bundle in "$bin"/*.bundle; do cp -R "$bundle" "$app/Contents/Resources/"; done
if [ -n "${ROOIBOS_VERSION:-}" ]; then
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $ROOIBOS_VERSION" "$app/Contents/Info.plist"
fi

identity="${ROOIBOS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -n 1)}"
if [ -z "$identity" ]; then
	echo "No Apple Development certificate; signing ad hoc." >&2
	identity="-"
fi
codesign --force --deep --sign "$identity" "$app"
echo "Built $app"
