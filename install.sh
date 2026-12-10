#!/bin/sh
# Installs (or updates) Insomnia from the latest GitHub release.
# Installa (o aggiorna) Insomnia dall'ultimo rilascio su GitHub:
#   curl -fsSL https://raw.githubusercontent.com/Andreavisi1/insomnia/main/install.sh | sh
#
# The Insomnia API client by Kong is also called "Insomnia.app": this script never touches it.
# Anche l'Insomnia di Kong (il client per le API) si chiama «Insomnia.app»: qui non si tocca mai.
set -e
REPO="Andreavisi1/insomnia"
ID="io.github.andreavisi1.insomnia"
APP="Insomnia.app"
ZIP="${INSOMNIA_ZIP:-https://github.com/$REPO/releases/latest/download/Insomnia.zip}"
SISTEMA="${INSOMNIA_APPLICAZIONI:-/Applications}"   # le prove usano cartelle finte
PERSONALE="$HOME/Applications"

di() { case "${LANG:-}" in it*) echo "$1" ;; *) echo "$2" ;; esac; }
id_di() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true; }
nostra() { [ "$(id_di "$1/$APP")" = "$ID" ]; }
libera() { [ ! -e "$1/$APP" ]; }

# Dove c'è già la nostra; se no in Applicazioni; se lì c'è un altro Insomnia.app, nella cartella personale.
if nostra "$SISTEMA"; then DEST="$SISTEMA"
elif nostra "$PERSONALE"; then DEST="$PERSONALE"
elif libera "$SISTEMA" && [ -w "$SISTEMA" ]; then DEST="$SISTEMA"
elif libera "$PERSONALE"; then DEST="$PERSONALE"
else
  di "C'è già un altro Insomnia.app sia in $SISTEMA sia in $PERSONALE: non li tocco." \
     "Another Insomnia.app is already in both $SISTEMA and $PERSONALE: not touching them."
  exit 1
fi
mkdir -p "$DEST"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
di "Scarico l'ultima versione di Insomnia…" "Downloading the latest Insomnia…"
curl -fsSL "$ZIP" -o "$TMP/Insomnia.zip"
mkdir "$TMP/x"
ditto -x -k "$TMP/Insomnia.zip" "$TMP/x"
nostra "$TMP/x" || { di "Lo zip scaricato non contiene Insomnia." "The downloaded zip doesn't contain Insomnia."; exit 1; }

# Chiude la versione vecchia (rimette il sonno com'era). «InsomniaMac» è solo la nostra, non quella di Kong.
[ -n "$INSOMNIA_PROVA" ] || { pkill -x InsomniaMac 2>/dev/null && sleep 1 || true; }
rm -rf "$DEST/$APP"     # qui può esserci solo la nostra: controllato sopra
ditto "$TMP/x/$APP" "$DEST/$APP"
xattr -dr com.apple.quarantine "$DEST/$APP" 2>/dev/null || true
[ -n "$INSOMNIA_PROVA" ] || open "$DEST/$APP"
di "Fatto: $DEST/$APP. Cerca gli occhi nella barra dei menu in alto." \
   "Done: $DEST/$APP. Look for the eyes in the menu bar."
