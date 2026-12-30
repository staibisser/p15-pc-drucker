#!/bin/bash
# Baut p15etiketten.app ohne die Lazarus-Oberflaeche und startet sie.
# Aufruf im Terminal: bash mac_bauen.sh
# In Lazarus geht dasselbe mit Cmd+F9. Die App stellt mac_app.sh fertig.
set -e
cd "$(dirname "$0")"

LAZBUILD=${LAZBUILD:-$(command -v lazbuild || true)}
for P in /Applications/Lazarus/lazbuild "$HOME"/*/lazarus/lazbuild \
         "$HOME"/*/*/lazarus/lazbuild; do
  if [ -z "$LAZBUILD" ] && [ -x "$P" ]; then LAZBUILD=$P; fi
done
if [ -z "$LAZBUILD" ]; then
  echo "lazbuild nicht gefunden. Ist Lazarus installiert?"; exit 1
fi

"$LAZBUILD" --build-mode=Mac p15etiketten.lpi
open p15etiketten.app
