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

echo "✓ Fertig: $DEST"
echo "  Starten mit: open \"$DEST\""
