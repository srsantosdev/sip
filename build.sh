#!/bin/bash
# Gera build/Sip.app (release, assinatura ad hoc).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
app=build/Sip.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Sip" "$app/Contents/MacOS/Sip"
cp Resources/Info.plist "$app/Contents/Info.plist"
strip -x "$app/Contents/MacOS/Sip"
codesign --force --sign - "$app"
echo "Pronto: $app"
