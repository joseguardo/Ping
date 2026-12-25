#!/bin/bash
# Compila y monta dist/Ping.app (firmada en local). No instala nada.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
A=dist/Ping.app/Contents
mkdir -p "$A/MacOS" "$A/Helpers" "$A/Resources"
# Ping guarda aquí el icono claro u oscuro al abrirse; hay que quitarlo para poder firmar.
rm -f dist/Ping.app/$'Icon\r'; xattr -c dist/Ping.app
# Borrar antes de copiar: sobrescribir un binario ya ejecutado invalida su firma en macOS.
rm -f "$A/MacOS/Ping" "$A/Helpers/ping-hook"
cp .build/release/Ping "$A/MacOS/Ping"
cp .build/release/ping-hook "$A/Helpers/ping-hook"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
"$A/MacOS/Ping" --iconset "$T/Ping.iconset"
iconutil -c icns "$T/Ping.iconset" -o "$A/Resources/Ping.icns"
cat > "$A/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.ping.panel</string>
<key>CFBundleName</key><string>Ping</string>
<key>CFBundleExecutable</key><string>Ping</string>
<key>CFBundleIconFile</key><string>Ping</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$A/Helpers/ping-hook"
codesign --force --sign - dist/Ping.app
echo "Listo: dist/Ping.app"
