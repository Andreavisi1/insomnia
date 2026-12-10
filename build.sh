#!/bin/sh
# Compila «Insomnia.app» (universale: Apple Silicon + Intel).
#   ./build.sh              → build/Insomnia.app
#   ./build.sh --pacchetti  → anche build/Insomnia.dmg e build/Insomnia.zip (quelli dei Rilasci)
#   ./build.sh --installa   → la installa con install.sh (dallo zip appena fatto) e la apre
# L'eseguibile si chiama «InsomniaMac»: «Insomnia» è il processo dell'app di Kong, e pkill li confonderebbe.
set -e
cd "$(dirname "$0")"
VERSIONE=$(cat VERSION)
NOME="Insomnia"
ESEGUIBILE="InsomniaMac"
ID="io.github.andreavisi1.insomnia"
APP="build/$NOME.app"

rm -rf "$APP" build/bin
mkdir -p build/bin "$APP/Contents/MacOS" "$APP/Contents/Resources"
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -parse-as-library -target "$ARCH-apple-macos13.0" \
    Sources/*.swift -o "build/bin/$ESEGUIBILE-$ARCH"
done
lipo -create -output "$APP/Contents/MacOS/$ESEGUIBILE" "build/bin/$ESEGUIBILE-arm64" "build/bin/$ESEGUIBILE-x86_64"
cp Resources/Insomnia.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>$NOME</string>
  <key>CFBundleDisplayName</key><string>$NOME</string>
  <key>CFBundleExecutable</key><string>$ESEGUIBILE</string>
  <key>CFBundleIconFile</key><string>Insomnia</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSIONE</string>
  <key>CFBundleVersion</key><string>$VERSIONE</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppSleepDisabled</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>$ID</string>
      <key>CFBundleURLSchemes</key><array><string>insomniamac</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null
# Firma «ad hoc»: basta per farla girare; non è una firma da sviluppatore Apple (vedi README).
codesign --force --sign - --identifier "$ID" "$APP"
echo "✓ $APP ($VERSIONE, $(lipo -archs "$APP/Contents/MacOS/$ESEGUIBILE"))"

zip_app() { rm -f build/Insomnia.zip; ditto -c -k --keepParent "$APP" build/Insomnia.zip; }

for OPZIONE in "$@"; do
  case "$OPZIONE" in
    --pacchetti)
      rm -rf build/dmg build/Insomnia.dmg
      mkdir -p build/dmg
      ditto "$APP" "build/dmg/$NOME.app"
      ln -s /Applications build/dmg/Applications
      hdiutil create -quiet -volname "$NOME" -srcfolder build/dmg -ov -format UDZO build/Insomnia.dmg
      zip_app
      echo "✓ build/Insomnia.dmg e build/Insomnia.zip"
      ;;
    --installa)
      zip_app
      INSOMNIA_ZIP="file://$(pwd | sed "s/ /%20/g")/build/Insomnia.zip" sh install.sh
      ;;
  esac
done
