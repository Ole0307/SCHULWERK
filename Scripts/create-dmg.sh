#!/bin/bash
# Baut die SCHULWERK-1.1.0.dmg aus der bereits gebauten, ad-hoc signierten
# Release-App unter dist/SCHULWERK.app.
#
# Wichtig:
# - Es wird keine Developer-ID und keine Notarisierung verwendet.
# - Die DMG ist für die lokale Weitergabe gedacht; Gatekeeper kann auf anderen
#   Macs eine Sicherheitswarnung anzeigen.
# - Die alte SCHULWERK-1.0.1.dmg wird von diesem Skript niemals angefasst.
# - Das Skript ist wiederholbar: Es ersetzt ausschließlich seine eigene
#   Zieldatei SCHULWERK-1.1.0.dmg und erzeugt eine neue SHA-256-Datei.
#   Byte-identische DMGs sind mit hdiutil/HFS+ nicht garantiert.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/SCHULWERK.app"
VERSION="1.1.0"
BUILD="2"
VOLUME_NAME="SCHULWERK $VERSION"
OUTPUT="$ROOT/dist/SCHULWERK-$VERSION.dmg"
CHECKSUM="$OUTPUT.sha256"
OLD_DMG="$ROOT/dist/SCHULWERK-1.0.1.dmg"

fail() {
    echo "Fehler: $*" >&2
    exit 1
}

[ -d "$APP" ] || fail "Release-App fehlt: $APP"
[ "$OUTPUT" != "$OLD_DMG" ] || fail "Das Skript darf die alte 1.0.1-DMG nicht überschreiben."

PLIST="$APP/Contents/Info.plist"
[ -f "$PLIST" ] || fail "Info.plist fehlt: $PLIST"

SHORT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
BUILD_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"

[ "$SHORT_VERSION" = "$VERSION" ] || fail "App-Version ist $SHORT_VERSION, erwartet $VERSION."
[ "$BUILD_VERSION" = "$BUILD" ] || fail "Build-Nummer ist $BUILD_VERSION, erwartet $BUILD."
[ "$BUNDLE_ID" = "de.schulwerk.app" ] || fail "Unerwartete Bundle-ID: $BUNDLE_ID"

codesign --verify --strict "$APP" || fail "Signatur der Release-App ist ungültig."
SIGNATURE_INFO="$(codesign -dv "$APP" 2>&1)"
case "$SIGNATURE_INFO" in
    *Signature=adhoc*) ;;
    *) fail "Die Release-App ist nicht ad-hoc signiert." ;;
esac

# QA-/Debug-Hooks dürfen im Release-Binary nicht enthalten sein.
if grep -aEq -- '--test-|SCHULWERK_SECTION|SCHULWERK_SETTINGS_SECTION' "$APP/Contents/MacOS/SCHULWERK"; then
    fail "Release-Binary enthält noch Debug-/Test-Hooks."
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/schulwerk-dmg.XXXXXX")"
STAGING="$WORK/staging"
MOUNT="$WORK/mount"
COPIED="$WORK/copied"
mkdir -p "$STAGING" "$MOUNT"
cleanup() {
    if mount | grep -Fq "on $MOUNT "; then
        hdiutil detach "$MOUNT" -force >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

# Schlichtes Installationslayout: App + Applications-Link, keine weiteren Dateien.
ditto "$APP" "$STAGING/SCHULWERK.app"
ln -s /Applications "$STAGING/Applications"

# Alte eigene DMG darf ersetzt werden; die 1.0.1-DMG bleibt unberührt.
rm -f "$OUTPUT" "$CHECKSUM"

echo "→ Erzeuge $OUTPUT …"
hdiutil create \
    -volname "$VOLUME_NAME" \
    -srcfolder "$STAGING" \
    -format UDZO \
    -fs HFS+ \
    -imagekey zlib-level=9 \
    -ov \
    "$OUTPUT" >/dev/null

echo "→ Prüfe DMG-Container …"
hdiutil verify "$OUTPUT" >/dev/null

echo "→ Hänge DMG zum Testen ein …"
hdiutil attach "$OUTPUT" -nobrowse -readonly -mountpoint "$MOUNT" >/dev/null

[ -d "$MOUNT/SCHULWERK.app" ] || fail "SCHULWERK.app fehlt in der DMG."
[ -L "$MOUNT/Applications" ] || fail "Applications-Link fehlt in der DMG."
[ "$(readlink "$MOUNT/Applications")" = "/Applications" ] || fail "Applications-Link zeigt nicht auf /Applications."

FILESYSTEM="$(diskutil info "$MOUNT" | awk -F': *' '/File System Personality/ {print $2; exit}')"
[ -n "$FILESYSTEM" ] || fail "Dateisystem der DMG konnte nicht ermittelt werden."
echo "  Dateisystem: $FILESYSTEM"

# App aus der DMG heraus kopieren und die Kopie erneut prüfen.
ditto "$MOUNT/SCHULWERK.app" "$COPIED"
codesign --verify --strict "$COPIED" || fail "Signatur der kopierten App ist ungültig."
COPIED_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$COPIED/Contents/Info.plist")"
COPIED_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$COPIED/Contents/Info.plist")"
COPIED_BUNDLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$COPIED/Contents/Info.plist")"
[ "$COPIED_VERSION" = "$VERSION" ] || fail "Kopierte App hat Version $COPIED_VERSION."
[ "$COPIED_BUILD" = "$BUILD" ] || fail "Kopierte App hat Build $COPIED_BUILD."
[ "$COPIED_BUNDLE" = "de.schulwerk.app" ] || fail "Kopierte App hat Bundle-ID $COPIED_BUNDLE."

echo "→ Werfe DMG wieder aus …"
hdiutil detach "$MOUNT" >/dev/null

echo "→ Erzeuge SHA-256 …"
shasum -a 256 "$OUTPUT" | tee "$CHECKSUM"

echo
echo "✓ Fertig: $OUTPUT"
echo "  Größe:   $(stat -f '%z' "$OUTPUT") Bytes"
echo "  Volume:  $VOLUME_NAME"
echo "  Hinweis: Ad-hoc signiert, nicht notarisiert. Gatekeeper kann auf anderen Macs eine Sicherheitswarnung anzeigen."
