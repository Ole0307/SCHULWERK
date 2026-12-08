#!/bin/bash
# Prüft die tatsächliche macOS-App-Identität von SCHULWERK.
#
# Dock zeigt das Icon des laufenden Prozesses (Assets.car). Stage Manager und
# Benachrichtigungen fragen dagegen Launch Services nach der App zur
# Bundle-ID. Liegt dort noch eine ältere Kopie (z. B. /Applications oder ein
# Xcode-Build), erscheint deren Symbol. Dieses Skript macht die Auflösung
# sichtbar und kann sie mit --repair auf das gewünschte Bundle zurücksetzen.
set -euo pipefail

cd "$(dirname "$0")/.."

BUNDLE_ID="de.schulwerk.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
APP="$PWD/dist/SCHULWERK.app"
REPAIR=0

for argument in "$@"; do
  case "$argument" in
    --repair) REPAIR=1 ;;
    *.app) APP="$argument" ;;
    *)
      echo "Unbekanntes Argument: $argument" >&2
      echo "Aufruf: $0 [--repair] [/pfad/zu/SCHULWERK.app]" >&2
      exit 2
      ;;
  esac
done

if [ ! -d "$APP" ]; then
  echo "Fehler: Bundle nicht gefunden: $APP" >&2
  exit 1
fi
APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"

registered_paths() {
  "$LSREGISTER" -dump 2>/dev/null | python3 -c '
import os, re, sys
bid = os.environ["SCHULWERK_BUNDLE_ID"]
seen = []
for record in sys.stdin.read().split("\n\n"):
    if not re.search(r"identifier:\s+" + re.escape(bid) + r"\b", record):
        continue
    for line in record.split("\n"):
        line = line.strip()
        if not line.startswith("path:"):
            continue
        path = line.split("path:", 1)[1].split(" (0x")[0].strip()
        if path and path not in seen:
            seen.append(path)
for path in seen:
    print(path)
'
}

resolved_app() {
  osascript -l JavaScript -e 'ObjC.import("AppKit"); var u = $.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier("'"$BUNDLE_ID"'"); u ? u.path.js : "nil"' 2>/dev/null || echo "nil"
}

export SCHULWERK_BUNDLE_ID="$BUNDLE_ID"

echo "== SCHULWERK App-Identität =="
echo "Bundle:        $APP"
echo "Bundle-ID:     $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist" 2>/dev/null || echo '?')"
echo "Signatur:      $(codesign -dv "$APP" 2>&1 | awk -F= '/^Identifier=/{print $2}')"
echo "Icon-Dateien:  $(ls "$APP/Contents/Resources" | grep -E 'AppIcon.icns|Assets.car' | tr '\n' ' ')"

echo
echo "Laufende Prozesse aus diesem Bundle:"
ps -Ao pid,lstart,command | grep -F "$APP/Contents/MacOS/SCHULWERK" | grep -v grep | sed 's/^/  /' || echo "  keiner"

echo
echo "Registrierte Kopien mit dieser Bundle-ID:"
registered_paths | sed 's/^/  - /' || true

echo
echo "Launch Services liefert: $(resolved_app)"

if [ "$REPAIR" = "1" ]; then
  echo
  echo "→ Reparatur: doppelte Registrierungen abmelden, Ziel-Bundle registrieren"
  while IFS= read -r path; do
    [ -z "$path" ] && continue
    [ "$path" = "$APP" ] && continue
    if "$LSREGISTER" -u "$path" >/dev/null 2>&1; then
      echo "  abgemeldet: $path"
    else
      echo "  übersprungen (nicht abmeldbar): $path"
    fi
  done < <(registered_paths)

  "$LSREGISTER" -f "$APP"
  touch "$APP"
  # Launch Services aktualisiert die Auflösung nicht immer synchron.
  # Kurz nachfassen, damit ein frischer Release-Build nicht fälschlich
  # "nil" meldet und die Registrierung als fehlgeschlagen gilt.
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if [ "$(resolved_app)" = "$APP" ]; then break; fi
    sleep 0.5
  done
fi

RESOLVED="$(resolved_app)"
echo
echo "Launch Services liefert jetzt: $RESOLVED"
if [ "$RESOLVED" != "$APP" ]; then
  echo "Warnung: Stage Manager und Benachrichtigungen würden weiterhin $RESOLVED verwenden." >&2
  echo "Behebung: $0 --repair \"$APP\"" >&2
  exit 1
fi

echo "OK: Bundle-ID, registrierte Kopie und Launch-Services-Auflösung stimmen überein."
