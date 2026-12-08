#!/bin/bash
# Ergänzt das vom Asset-Katalog erzeugte AppIcon.icns um alle Größen bis
# 1024 px. Xcode legt für macOS nur ein "ausgedünntes" icns mit 16- und
# 128-pt-Repräsentationen ab; Stage Manager, App-Umschalter und
# macOS-Benachrichtigungen brauchen jedoch die großen Varianten und zeigen
# sonst ein generisches Symbol.
set -euo pipefail

ROOT="${SRCROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
MASTER="$ROOT/SCHULWERK/Assets.xcassets/AppIcon.appiconset/icon_512@2x.png"
RESOURCES="${TARGET_BUILD_DIR:-${BUILT_PRODUCTS_DIR:-}}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:-SCHULWERK.app/Contents/Resources}"

if [ ! -f "$MASTER" ]; then
  echo "Fehler: AppIcon-Master fehlt: $MASTER" >&2
  exit 1
fi
if [ ! -d "$RESOURCES" ]; then
  echo "Fehler: Ressourcenordner fehlt: $RESOURCES" >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"

make_icon() {
  sips -z "$2" "$2" "$MASTER" --out "$ICONSET/$1" >/dev/null
}

make_icon icon_16x16.png 16
make_icon icon_16x16@2x.png 32
make_icon icon_32x32.png 32
make_icon icon_32x32@2x.png 64
make_icon icon_128x128.png 128
make_icon icon_128x128@2x.png 256
make_icon icon_256x256.png 256
make_icon icon_256x256@2x.png 512
make_icon icon_512x512.png 512
make_icon icon_512x512@2x.png 1024

iconutil -c icns "$ICONSET" -o "$RESOURCES/AppIcon.icns"
echo "✓ AppIcon.icns mit 16–1024 px geschrieben: $RESOURCES/AppIcon.icns"
