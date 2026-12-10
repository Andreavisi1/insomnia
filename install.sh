#!/bin/sh
# Installa (o aggiorna) Niente Nanna dall'ultimo rilascio su GitHub:
#   curl -fsSL https://raw.githubusercontent.com/Andreavisi1/niente-nanna/main/install.sh | sh
set -e
REPO="Andreavisi1/niente-nanna"
NOME="Niente Nanna"
DEST=/Applications
[ -w "$DEST" ] || DEST="$HOME/Applications"
mkdir -p "$DEST"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "Scarico l'ultima versione…"
curl -fsSL "https://github.com/$REPO/releases/latest/download/NienteNanna.zip" -o "$TMP/NienteNanna.zip"
ditto -x -k "$TMP/NienteNanna.zip" "$TMP"

pkill -x NienteNanna 2>/dev/null && sleep 1 || true   # chiude la versione vecchia (rimette il sonno com'era)
rm -rf "$DEST/$NOME.app"
ditto "$TMP/$NOME.app" "$DEST/$NOME.app"
xattr -dr com.apple.quarantine "$DEST/$NOME.app" 2>/dev/null || true
open "$DEST/$NOME.app"
echo "Fatto: $DEST/$NOME.app. Cerca gli occhi nella barra dei menu in alto."
