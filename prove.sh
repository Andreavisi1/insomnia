#!/bin/sh
# Prove di Insomnia. Non tocca il sonno vero del Mac: usa un pmset finto e cartelle finte.
set -e
cd "$(dirname "$0")"
mkdir -p build/prove
xcrun swiftc -swift-version 5 Sources/Motore.swift Sources/Energia.swift tests/main.swift -o build/prove/prove
build/prove/prove

echo
echo "Guardiano (l'app viene chiusa a forza, pmset deve tornare a 0 da solo):"
D="$(pwd)/build/prove/guardiano con spazi"
rm -rf "$D"; mkdir -p "$D"
cp tests/pmset-finto.sh "$D/pmset"; chmod +x "$D/pmset"

echo 1 > "$D/stato"
build/prove/prove "$D/pmset" "$D" 2
[ "$(cat "$D/stato")" = 1 ] || { echo "✗ pmset tornato a 0 troppo presto"; exit 1; }
sleep 4
[ "$(cat "$D/stato")" = 0 ] && echo "✓ alla scadenza pmset torna a 0 anche senza l'app" \
  || { echo "✗ pmset è rimasto a $(cat "$D/stato")"; exit 1; }
[ ! -e "$D/guardiano" ] && echo "✓ il file del guardiano è stato tolto" || { echo "✗ file del guardiano rimasto"; exit 1; }

echo 1 > "$D/stato"
build/prove/prove "$D/pmset" "$D" 2 disarma
sleep 4
[ "$(cat "$D/stato")" = 1 ] && echo "✓ un guardiano disarmato non tocca niente" \
  || { echo "✗ il guardiano disarmato ha cambiato pmset"; exit 1; }

echo
echo "Installer (cartelle finte; non tocca mai l'Insomnia di Kong):"
I="$(pwd)/build/prove/installer"
rm -rf "$I"; mkdir -p "$I/sistema" "$I/casa" "$I/zip"
finta() {  # finta <cartella dell'app> <bundle id> <segno>
  mkdir -p "$1/Contents"
  plutil -create xml1 "$1/Contents/Info.plist"
  plutil -insert CFBundleIdentifier -string "$2" "$1/Contents/Info.plist"
  echo "$3" > "$1/segno"
}
finta "$I/zip/Insomnia.app" io.github.andreavisi1.insomnia nostra
(cd "$I/zip" && ditto -c -k --keepParent Insomnia.app ../Insomnia.zip)
installa() { HOME="$I/casa" INSOMNIA_APPLICAZIONI="$I/sistema" INSOMNIA_ZIP="file://$I/Insomnia.zip" INSOMNIA_PROVA=1 \
  LANG=it_IT.UTF-8 sh install.sh >/dev/null; }

installa
[ "$(cat "$I/sistema/Insomnia.app/segno")" = nostra ] && echo "✓ Applicazioni libera: si installa lì" \
  || { echo "✗ non installata in Applicazioni"; exit 1; }
rm -rf "$I/sistema/Insomnia.app"

finta "$I/sistema/Insomnia.app" com.insomnia.app kong
installa
[ "$(cat "$I/sistema/Insomnia.app/segno")" = kong ] && echo "✓ l'Insomnia di Kong in Applicazioni è rimasta intatta" \
  || { echo "✗ l'Insomnia di Kong è stata toccata"; exit 1; }
[ "$(cat "$I/casa/Applications/Insomnia.app/segno")" = nostra ] && echo "✓ la nostra è andata in ~/Applications" \
  || { echo "✗ la nostra non è in ~/Applications"; exit 1; }
echo vecchia > "$I/casa/Applications/Insomnia.app/segno"
installa
[ "$(cat "$I/casa/Applications/Insomnia.app/segno")" = nostra ] && [ "$(cat "$I/sistema/Insomnia.app/segno")" = kong ] \
  && echo "✓ l'aggiornamento sostituisce la nostra, sempre lontano da Kong" || { echo "✗ aggiornamento sbagliato"; exit 1; }

rm -rf "$I/casa/Applications/Insomnia.app"
finta "$I/casa/Applications/Insomnia.app" com.altra.app altra
if installa 2>/dev/null; then echo "✗ con due Insomnia di altri doveva fermarsi"; exit 1; fi
[ "$(cat "$I/sistema/Insomnia.app/segno")" = kong ] && [ "$(cat "$I/casa/Applications/Insomnia.app/segno")" = altra ] \
  && echo "✓ con un altro Insomnia.app in tutte e due le cartelle si ferma e non tocca niente" \
  || { echo "✗ ha toccato un Insomnia.app di altri"; exit 1; }

echo
echo "Menu (costruito senza cliccare, su un sistema finto):"
xcrun swiftc -swift-version 5 -parse-as-library -D PROVA_MENU Sources/*.swift -o build/prove/menu 2>/dev/null
build/prove/menu
