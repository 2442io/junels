#!/usr/bin/env bash
# Baut die macOS-App und verpackt sie als .dmg.
# Optional: DEVELOPER_ID="Developer ID Application: Name (TEAMID)" für Signatur,
#           NOTARY_PROFILE=<notarytool-Profil> für Notarisierung.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/app"
VER="$(grep '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f1)"
[ -d "$ROOT/packages/agent_engine/macos/Frameworks/AgentEngine.xcframework" ] || bash "$ROOT/scripts/build_apple_framework.sh"

flutter build macos --release
APP="$(find build/macos/Build/Products/Release -maxdepth 1 -name '*.app' | head -1)"
[ -n "$APP" ] || { echo "App nicht gefunden"; exit 1; }

# ---- Belvin Helfer (Computer bedienen): eigenes kleines Programm OHNE Sandbox, liegt in der App
HELP="$APP/Contents/Helpers/Junels Helfer.app"
rm -rf "$HELP"
mkdir -p "$HELP/Contents/MacOS"
HTMP="$(mktemp -d)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
  xcrun swiftc -O -sdk "$SDK" -target "$arch-apple-macos12.0" \
    -o "$HTMP/helper-$arch" "$ROOT/scripts/macos/helper/JunelsHelper.swift"
done
lipo -create "$HTMP/helper-arm64" "$HTMP/helper-x86_64" -output "$HELP/Contents/MacOS/JunelsHelfer"
rm -rf "$HTMP"
cat > "$HELP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.t24.offlineAgent.helper</string>
  <key>CFBundleName</key><string>Belvin Helfer</string>
  <key>CFBundleDisplayName</key><string>Belvin Helfer</string>
  <key>CFBundleExecutable</key><string>JunelsHelfer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VER</string>
  <key>CFBundleVersion</key><string>$VER</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>Belvin Helfer</string>
    <key>CFBundleURLSchemes</key><array><string>junels-helfer</string></array>
  </dict></array>
</dict></plist>
PLIST
echo "==> Belvin Helfer gebaut"

# ---- Haru (hört und spricht gleichzeitig): eigene Bibliothek, wird nur geladen, wenn man den Versuch einschaltet.
# Misslingt der Bau, erscheint die App trotzdem – der Schalter meldet dann, dass es hier nicht geht.
bash "$ROOT/scripts/build_speech.sh" "$APP/Contents/Frameworks/libbelvinspeech.dylib" || echo "::warning::Haru-Bibliothek nicht gebaut"

if [ -n "${DEVELOPER_ID:-}" ]; then
  echo "==> Signiere mit $DEVELOPER_ID"
  # Helfer zuerst und ohne Sandbox – nicht mit --deep (das gäbe ihm die Sandbox der App)
  codesign --force --options runtime --timestamp -s "$DEVELOPER_ID" "$HELP"
  find "$APP/Contents/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) | while read -r f; do
    codesign --force --options runtime --timestamp -s "$DEVELOPER_ID" "$f"
  done
  codesign --force --options runtime --timestamp \
    --entitlements macos/Runner/Release.entitlements -s "$DEVELOPER_ID" "$APP"
fi

if [ -z "${DEVELOPER_ID:-}" ] && [ -n "${MAC_SIGN_IDENTITY:-}" ]; then
  # eigenes (selbst signiertes) Zertifikat: gleiche Signatur bei jedem Build,
  # damit macOS den App-Container (Modelle, Chats) der neuen Version zuordnet
  echo "==> Signiere mit $MAC_SIGN_IDENTITY"
  find "$APP/Contents/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) | while read -r f; do
    codesign --force --sign "$MAC_SIGN_IDENTITY" "$f"
  done
  codesign --force --sign "$MAC_SIGN_IDENTITY" "$HELP"
  codesign --force --sign "$MAC_SIGN_IDENTITY" --entitlements macos/Runner/Release.entitlements "$APP"
  codesign --verify --verbose "$APP" || echo "Warnung: Signaturprüfung meldet Probleme"
  codesign -d -r- "$APP" 2>&1 | tail -1
fi

mkdir -p "$ROOT/dist"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Programme"
DMG="$ROOT/dist/OfflineAgent-$VER-macos.dmg"
rm -f "$DMG"
hdiutil create -volname "Belvin" -srcfolder "$STAGE" -ov -format UDZO "$DMG" > /dev/null
rm -rf "$STAGE"

if [ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARY_PROFILE:-}" ]; then
  echo "==> Notarisiere"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi

echo
echo "DMG: $DMG"
if [ -z "${DEVELOPER_ID:-}" ]; then
  echo "Hinweis: ohne Developer-ID ad-hoc signiert. Auf einem anderen Mac beim ersten Start"
  echo "Rechtsklick → Öffnen bzw. Systemeinstellungen → Datenschutz & Sicherheit → Trotzdem öffnen."
fi
