#!/bin/bash
# Baut SCHULWERK im Release-Modus und legt eine startbare App unter dist/ ab.
set -euo pipefail

cd "$(dirname "$0")/.."

echo "→ Release bauen …"
xcodebuild \
  -project SCHULWERK.xcodeproj \
  -target SCHULWERK \
  -configuration Release \
  SYMROOT="$PWD/build" \
  build

APP="$PWD/build/Release/SCHULWERK.app"
DEST="$PWD/dist/SCHULWERK.app"

if [ ! -d "$APP" ]; then
  echo "Fehler: $APP wurde nicht erzeugt." >&2
  exit 1
fi

mkdir -p "$PWD/dist"
rm -rf "$DEST"
ditto "$APP" "$DEST"
codesign --force --sign - "$DEST"

# Launch Services: Stage Manager und Benachrichtigungen fragen die App über
# die Bundle-ID ab. Liegen dort ältere Kopien (/Applications, Xcode-Build,
# DMG), zeigen sie deren Symbol. Deshalb alle fremden Registrierungen
# abmelden und ausschließlich dieses Release-Bundle registrieren.
if ! "$PWD/Scripts/app-identity.sh" --repair "$DEST"; then
  echo "Warnung: Launch Services liefert weiterhin eine andere Kopie." >&2
fi
touch "$DEST"

# Icon-Repräsentationen im fertigen Bundle prüfen.
if [ -f "$DEST/Contents/Resources/AppIcon.icns" ]; then
  ICON_CHECK="$(mktemp -d)"
  if iconutil -c iconset "$DEST/Contents/Resources/AppIcon.icns" -o "$ICON_CHECK/AppIcon.iconset" >/dev/null 2>&1; then
    echo "  Icon-Repräsentationen: $(ls "$ICON_CHECK/AppIcon.iconset" | wc -l | tr -d ' ')"
  fi
  rm -rf "$ICON_CHECK"
fi

echo "✓ Fertig: $DEST"
echo "  Starten mit: open \"$DEST\""
