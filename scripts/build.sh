#!/bin/bash
# Compila y monta dist/Ping.app (firmada en local). No instala nada.
set -euo pipefail
cd "$(dirname "$0")/.."
# El commit queda en la app: scripts/install.py solo instala lo que está en main de GitHub.
COMMIT=""
if [ -e .git ]; then COMMIT=$(git rev-parse HEAD); [ -z "$(git status --porcelain)" ] || COMMIT="$COMMIT-dirty"; fi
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
cat > "$A/Info.plist" <<P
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
<key>NSMicrophoneUsageDescription</key><string>Ping uses the microphone only while you dictate a prompt. Audio stays on this Mac.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Ping turns what you dictate into text, on this Mac.</string>
<key>PingCommit</key><string>$COMMIT</string>
</dict></plist>
P
codesign --force --sign - "$A/Helpers/ping-hook"
# Con un requisito fijo, macOS conserva los permisos (micrófono, pantalla) al actualizar; sin él dependen de cada compilación.
codesign --force --sign - -r='designated => identifier "local.ping.panel"' dist/Ping.app
# La extensión compañera de VS Code: un .vsix es un zip con su manifiesto.
python3 - <<'P'
import json, zipfile
p = json.load(open("vscode/package.json")); out = "dist/ping-companion.vsix"
manifest = f"""<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
<Metadata><Identity Language="en-US" Id="{p['name']}" Version="{p['version']}" Publisher="{p['publisher']}"/><DisplayName>{p['displayName']}</DisplayName><Description xml:space="preserve">{p['description']}</Description>
<Properties><Property Id="Microsoft.VisualStudio.Code.Engine" Value="{p['engines']['vscode']}"/><Property Id="Microsoft.VisualStudio.Code.ExtensionKind" Value="ui"/></Properties></Metadata>
<Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation><Dependencies/>
<Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/></Assets>
</PackageManifest>"""
types = '<?xml version="1.0" encoding="utf-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json"/><Default Extension=".js" ContentType="application/javascript"/><Default Extension=".vsixmanifest" ContentType="text/xml"/></Types>'
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("extension.vsixmanifest", manifest); z.writestr("[Content_Types].xml", types)
    for f in ("package.json", "extension.js"): z.write("vscode/" + f, "extension/" + f)
P
echo "Listo: dist/Ping.app y dist/ping-companion.vsix"
