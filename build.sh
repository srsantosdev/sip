#!/bin/bash
# Gera .build/Sip.app (release, assinatura ad hoc).
# Fica em .build, pasta oculta, para o Spotlight não listar um segundo Sip.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
app=.build/Sip.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
bin=$(swift build -c release --show-bin-path)
cp "$bin/Sip" "$bin/sip-hook" "$app/Contents/MacOS/"
cp Resources/agents.js Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/Info.plist"
strip -x "$app/Contents/MacOS/"*
codesign --force --sign - "$app/Contents/MacOS/sip-hook"
codesign --force --sign - "$app"
echo "Pronto: $app"
