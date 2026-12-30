#!/bin/bash
# Macht aus der frisch kompilierten Datei p15etiketten die fertige App
# p15etiketten.app. Lazarus ruft das Skript nach jedem Kompilieren selbst auf
# (Projekteinstellungen, Compilerbefehle, "Ausfuehren nach"). Es kompiliert
# nicht und startet nichts.
#
# Noetig ist das, weil macOS Bluetooth nur Programmen erlaubt, die in ihrer
# Info.plist sagen, wofuer sie es brauchen.
set -e
[ "$(uname)" = Darwin ] || exit 0
cd "$(dirname "$0")"

PROG=p15etiketten
APP="$PROG.app"

if [ ! -f "$PROG" ]; then
  # Nichts neu gelinkt: eine schon fertige App bleibt, wie sie ist.
  if codesign --verify --deep --strict "$APP" 2>/dev/null; then
    echo "$APP ist aktuell."; exit 0
  fi
  echo "Fehler: $PROG fehlt. Bitte in Lazarus mit Cmd+F9 kompilieren."; exit 1
fi

case "$(lipo -archs "$PROG")" in
  *arm64*) LIB=macos-arm64 ;;
  *)       LIB=macos-x64 ;;
esac

# In einem Temp-Ordner zusammenstellen und erst fertig signiert austauschen.
# So stoert eine noch laufende App nicht, und bei einem Fehler bleibt die alte.
TEMP=$(mktemp -d "${TMPDIR:-/tmp}/p15etiketten.XXXXXX")
trap 'rm -rf "$TEMP"' EXIT
NEU="$TEMP/$APP"
mkdir -p "$NEU/Contents/MacOS" "$NEU/Contents/Resources"
cp "$PROG" "$NEU/Contents/MacOS/$PROG"
cp "simpleble/lib/$LIB/libsimplecble.dylib" "$NEU/Contents/MacOS/"
cp simpleble/LICENSE.md "$NEU/Contents/Resources/SimpleBLE-LICENSE.md"
cat > "$NEU/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>p15etiketten</string>
  <key>CFBundleIdentifier</key><string>local.p15etiketten</string>
  <key>CFBundleName</key><string>P15 Etiketten</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>0.2</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSBluetoothAlwaysUsageDescription</key><string>Zum Drucken auf dem Pristar P15.</string>
</dict></plist>
PLIST
xattr -cr "$NEU"
codesign --force --sign - "$NEU/Contents/MacOS/libsimplecble.dylib"
codesign --force --sign - "$NEU"
codesign --verify --deep --strict "$NEU"

rm -rf "$APP"
mv "$NEU" "$APP"
# Die nackte Datei nicht starten, sie hat keine Bluetooth-Erlaubnis. Deshalb im
# Finder ausblenden. Loeschen waere schlecht: Lazarus wuerde dann bei jedem F9
# neu bauen, und macOS fragt nach jedem neuen Bau wieder nach Bluetooth.
chflags hidden "$PROG"
echo "Fertig: $PWD/$APP"
