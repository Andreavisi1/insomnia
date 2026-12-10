#!/bin/sh
# Prove di Niente Nanna. Non tocca il sonno vero del Mac: usa un pmset finto.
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
echo "Menu (costruito senza cliccare; pmset non si tocca):"
xcrun swiftc -swift-version 5 -parse-as-library -D PROVA_MENU Sources/*.swift -o build/prove/menu 2>/dev/null
build/prove/menu
