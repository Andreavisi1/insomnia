#!/bin/sh
# Compila «Niente Nanna.app» (universale: Apple Silicon + Intel).
#   ./build.sh              → build/Niente Nanna.app
#   ./build.sh --pacchetti  → anche build/NienteNanna.dmg e build/NienteNanna.zip (quelli dei Rilasci)
#   ./build.sh --installa   → la copia in Applicazioni e la apre
set -e
cd "$(dirname "$0")"
VERSIONE=$(cat VERSION)
NOME="Niente Nanna"
APP="build/$NOME.app"

rm -rf "$APP" build/bin
mkdir -p build/bin "$APP/Contents/MacOS" "$APP/Contents/Resources"
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -parse-as-library -target "$ARCH-apple-macos13.0" \
    Sources/*.swift -o "build/bin/NienteNanna-$ARCH"
done
lipo -create -output "$APP/Contents/MacOS/NienteNanna" build/bin/NienteNanna-arm64 build/bin/NienteNanna-x86_64
cp Resources/NienteNanna.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.andreavisi1.nientenanna</string>
  <key>CFBundleName</key><string>$NOME</string>
  <key>CFBundleDisplayName</key><string>$NOME</string>
  <key>CFBundleExecutable</key><string>NienteNanna</string>
  <key>CFBundleIconFile</key><string>NienteNanna</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSIONE</string>
  <key>CFBundleVersion</key><string>$VERSIONE</string>
  <key>CFBundleDevelopmentRegion</key><string>it</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>Licenza MIT</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>io.github.andreavisi1.nientenanna</string>
      <key>CFBundleURLSchemes</key><array><string>nientenanna</string></array>
    </dict>
  </array>
</dict>
</plist>
EOF
plutil -lint "$APP/Contents/Info.plist" >/dev/null
# Firma «ad hoc»: basta per farla girare; non è una firma da sviluppatore Apple (vedi README).
codesign --force --sign - --identifier io.github.andreavisi1.nientenanna "$APP"
echo "✓ $APP ($VERSIONE, $(lipo -archs "$APP/Contents/MacOS/NienteNanna"))"

for OPZIONE in "$@"; do
  case "$OPZIONE" in
    --pacchetti)
      rm -rf build/dmg build/NienteNanna.dmg build/NienteNanna.zip
      mkdir -p build/dmg
      ditto "$APP" "build/dmg/$NOME.app"
      ln -s /Applications build/dmg/Applicazioni
      hdiutil create -quiet -volname "$NOME" -srcfolder build/dmg -ov -format UDZO build/NienteNanna.dmg
      ditto -c -k --keepParent "$APP" build/NienteNanna.zip
      echo "✓ build/NienteNanna.dmg e build/NienteNanna.zip"
      ;;
    --installa)
      DEST=/Applications
      [ -w "$DEST" ] || DEST="$HOME/Applications"
      mkdir -p "$DEST"
      pkill -x NienteNanna 2>/dev/null && sleep 1 || true
      rm -rf "$DEST/$NOME.app"
      ditto "$APP" "$DEST/$NOME.app"
      open "$DEST/$NOME.app"
      echo "✓ installata in $DEST: guarda gli occhi nella barra in alto"
      ;;
  esac
done
