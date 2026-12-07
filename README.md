# SCHULWERK

Native macOS-App für Berufsschüler:innen – gebaut für den Alltag einer Ausbildung als Fachinformatiker:in für Systemintegration. Stundenplan, Noten, Prüfungen, Aufgaben, Anwesenheit, Lernplanung, Karteikarten, Notizen, Dokumente, IT-Werkzeuge und Ausbildungsfortschritt in einer ruhigen, schnellen Oberfläche. Optional mit echter WebUntis-Anbindung für Stundenplan und Vertretungen. Alle Daten bleiben lokal, ohne Konto, ohne Cloud.

![Plattform](https://img.shields.io/badge/macOS-15%2B-black) ![Swift](https://img.shields.io/badge/Swift-5-orange) ![Tests](https://img.shields.io/badge/Tests-67%20gr%C3%BCn-brightgreen)

---

## Auf einen Blick

- **25 Bereiche** in sechs Gruppen – jeder Bereich ist funktionsfähig, kein Platzhalter.
- **WebUntis-Integration**: echte Verbindung über die JSON-RPC-Schnittstelle, Stundenplan- und Vertretungssynchronisation, Dashboard-Widget, Auto-Sync und Passwort im macOS-Schlüsselbund.
- **Lokale Persistenz** als atomar geschriebene JSON-Datei mit Autosave, Versionierung, Backups, Import und Export.
- **Eigene Rechenkerne** für Noten, Subnetting, Karteikarten (SM-2), Datumslogik, CSV und IT-Tools – unit-getestet.
- **Eigenes Designsystem** mit Liquid Glass (macOS 26) und Material-Fallback, Light/Dark, zehn Akzentfarben.
- **Systemintegration**: globale Suche, Schnelleingabe mit natürlicher Sprache, Menüleisten-Widget, Dock-Badge, lokale Benachrichtigungen, Tastaturkürzel, Onboarding.
- **Demo-Modus** für Präsentation und QA, ohne echte Daten anzufassen.

---

## Voraussetzungen

| Anforderung | Version |
|---|---|
| macOS | 15.0 Sequoia oder neuer |
| Xcode | 16.0 oder neuer (Projektformat `objectVersion = 77`) |
| Swift | 5 (Language Mode) |
| Signierung | Ad-hoc (`CODE_SIGN_IDENTITY = "-"`), kein Entwicklerkonto nötig |

Die App nutzt SwiftUI, Charts, PDFKit, UserNotifications und Carbon-Hotkeys. Es gibt keine externen Abhängigkeiten, kein Swift Package, kein CocoaPods.

---

## Schnellstart

```bash
# Projekt öffnen
open SCHULWERK.xcodeproj

# oder direkt bauen
xcodebuild -project SCHULWERK.xcodeproj -target SCHULWERK -configuration Debug build

# App starten
open build/Debug/SCHULWERK.app
```

In Xcode: Scheme **SCHULWERK** wählen, ⌘R. Die App startet beim ersten Mal mit einem Onboarding (Name, Ausbildungsbetrieb, Zeitraum, Fächer, Schuldays). Alles lässt sich später in den Einstellungen ändern.

### Demo-Modus

```bash
SCHULWERK_DATA_DIR=/tmp/schulwerk-demo \
  ./build/Debug/SCHULWERK.app/Contents/MacOS/SCHULWERK --demo
```

`--demo` erzeugt beim ersten Start einen vollständigen, realistischen Datenbestand (Halbjahr um das heutige Datum, Fächer, Lehrkräfte, Stundenplan, Noten, Prüfungen, Aufgaben, Karteikarten, Notizen, Dokumente, Ausbildungsmeilensteine). `SCHULWERK_DATA_DIR` lenkt die Daten in ein separates Verzeichnis, damit die echten Daten unberührt bleiben.

Für Screenshots oder gezielte QA lässt sich der Startbereich setzen:

```bash
SCHULWERK_DATA_DIR=/tmp/schulwerk-tools SCHULWERK_SECTION=tools \
  ./build/Debug/SCHULWERK.app/Contents/MacOS/SCHULWERK --demo
```

Gültige Werte sind die Rohwerte aus `AppSection` (z. B. `dashboard`, `calendar`, `schedule`, `substitutions`, `weekOverview`, `holidays`, `tasks`, `homework`, `exams`, `grades`, `attendance`, `classBook`, `studyPlanner`, `flashcards`, `notes`, `knowledge`, `documents`, `pdfTools`, `subjects`, `teachers`, `classes`, `tools`, `progress`, `statistics`, `settings`).

---

## Tests

```bash
xcodebuild test -project SCHULWERK.xcodeproj -scheme SCHULWERK \
  -destination 'platform=macOS' -configuration Debug
```

67 Unit-Tests in `SchulwerkTests/CoreTests.swift` und `SchulwerkTests/WebUntisTests.swift`, unter anderem:

- **Noten**: einfacher/gewichteter Schnitt, Ausschluss, Prozent- und Punktegrenzen, Zielnote, Trend, „Was brauche ich noch?“-Rechnung.
- **Subnetting**: /26, /24, /31, /32, Maskenparsing, ungültige Adressen, Binärdarstellung, Aufteilen, Präfix für Hostanzahl, IPv6-Kürzen/Expandieren.
- **Datum**: Wochentagsnummern, ISO-KW, nächster Schultag inkl. Ferien, Schultage zählen, Monatsraster, Zeitformat.
- **Karteikarten**: erster/zweiter Review, Fehlschlag-Reset, Intervallwachstum (SM-2).
- **Persistenz**: vollständiger Roundtrip, Backup/Restore, Import/Export, Ablehnung ungültiger JSON, Schema-Schutz.
- **CSV**: Export/Import von Noten, Fehlerfälle, Quoting-Parser.
- **IT-Tools**: Basiskonverter, RAID, MAC-Format, JSON-Validierung, Regex, Passwortlängen.
- **WebUntis**: Server-Normalisierung, JSON-RPC-Transport und Cookie-Sitzung, Re-Authentifizierung, Fehlerabbildung, Stundenplan-/Vertretungs-Mapping, Duplikaterkennung, Schutz manueller Daten, Offline-Verhalten, Persistenz, Keychain und Backup-Ausschluss.

Die Tests laufen gegen die Rechenkerne und den Store mit temporären Verzeichnissen – nie gegen die echten Nutzerdaten. Die WebUntis-Tests verwenden ausschließlich Mock-Antworten und benötigen keine Zugangsdaten.

---

## Funktionsbereiche

### Übersicht

| Bereich | Funktionen |
|---|---|
| **Dashboard** | Begrüßung mit Ausbildungsfortschritt, Kennzahlen (nächster Schultag, nächste Prüfung, offene Aufgaben, Durchschnitt), konfigurierbare Widgets inkl. WebUntis, Mitteilungen, Schnellaktionen. |
| **Kalender** | Monats-, Wochen- und Tagesansicht; Unterricht, Prüfungen, Aufgaben, Termine und Ferien zusammengeführt; WebUntis-Stunden als externe Einträge; Tagesübersicht; Termine anlegen und bearbeiten. |
| **Stundenplan** | Wochenraster mit Zeitachse, Drag & Drop zwischen Tagen, Block-/Vertretungs-/Entfallstunden, Duplizieren, Löschen, Raum- und Lehrkraftanzeige, „Jetzt“-Linie, Tages-/Wochen-/Monatsmodus; synchronisierte WebUntis-Stunden sind gekennzeichnet. |
| **Vertretungen** | Vertretungsplan aus WebUntis: Ausfälle, Vertretungen, Raum- und Lehrkraftwechsel, Verschiebungen, zusätzliche Stunden; Filter nach Zeitraum und Art, „Neu“-Markierung, Erkennungszeitpunkt, Offline-Ansicht. |
| **Schulwochen** | Kalenderwochen mit allen Berufsschultagen, Stunden, Entfall, Ferien, Halbjahresfortschritt und Rückschau. |
| **Ferien & Feiertage** | Ferien, Feiertage und schulfreie Tage pflegen, Zeiträume und Countdown, Auswirkung auf den nächsten Schultag. |

### Organisation

| Bereich | Funktionen |
|---|---|
| **Aufgaben** | Status (offen/läuft/erledigt), Priorität, Fälligkeit, Fach, Wiederholung, Filter, Sortierung, Überfällig-Ansicht, Schnellanlage. |
| **Hausaufgaben** | Hausaufgaben getrennt von allgemeinen Aufgaben, mit Fach, Fälligkeit und Erledigt-Status; erscheinen im Dashboard und Kalender. |
| **Prüfungen** | Klassenarbeiten, Prüfungen, Präsentationen und Projekte; Datum, Raum, Gewichtung, Ergebnis, Countdown, Vorbereitungsstatus. |
| **Noten** | Noten erfassen (schriftlich/mündlich/Test/Projekt/…), Gewichtung, Ausschluss, Halbjahres- und Gesamtschnitt, Zielnoten-Rechner, Trend, Verteilung, CSV-Export/-Import. |
| **Anwesenheit** | Anwesenheitsstatus je Unterrichtstag (anwesend, entschuldigt, unentschuldigt, verspätet, befreit, entfallen), Fehlzeitenquote, Verlauf. |
| **Klassenheft** | Unterrichtsinhalte, Hausaufgaben und Bemerkungen pro Stunde dokumentieren und durchsuchen. |

### Lernen

| Bereich | Funktionen |
|---|---|
| **Lernplaner** | Lern-Sessions planen, Fach und Dauer festlegen, Wochenpensum und erledigte Zeit verfolgen. |
| **Karteikarten** | Stapel pro Fach, Karten anlegen/bearbeiten, SM-2-Wiederholungsplanung, Fälligkeitszähler, Lernmodus mit Bewertung. |
| **Notizen** | Ordner, Markdown-Editor mit Vorschau, Tags, Fachzuordnung, Anhänge, Pinnen, Suche, Automatisch-gespeichert-Status. |
| **Wissensdatenbank** | Wissensartikel nach Kategorie und Fach, Markdown, Tags, Volltextsuche, Verknüpfung mit Notizen. |

### Ressourcen

| Bereich | Funktionen |
|---|---|
| **Dokumente** | Import von PDF, Bildern, Office- und Textdateien, Kategorien, Fächer, Favoriten, Volltextsuche, Vorschau, Export, Löschen. |
| **PDF-Werkzeuge** | PDF-Bibliothek, Seitenansicht, Zoom, Textsuche, Seitenminiaturen, Lesezeichen und Markierungen – dauerhaft in der PDF gespeichert. |
| **Fächer** | Fächer anlegen, Kürzel, Farbe, Lehrkraft, Gewichtung, Archivierung, Wochenstunden. |
| **Lehrkräfte** | Kontaktdaten, Fächer, Stunden, persönliche Notizen, E-Mail-Versand. |
| **Klasse** | Klassenprofil, Klassenlehrer:in, Mitschüler:innen-Liste, Notizen. |
| **IT-Werkzeuge** | IPv4-Subnetting (berechnen und aufteilen), IPv6-Grundlagen, Port-Referenz, OSI/TCP-IP, MAC-Adressen, Zahlensysteme, ASCII, Größen- und Datenraten-Umrechner, RAID-Rechner, Speicherplatz, Passwortgenerator, JSON-Formatter, Regex-Tester. |

### Ausbildung & System

| Bereich | Funktionen |
|---|---|
| **Ausbildung** | Ausbildungsbetrieb, Beginn/Ende, verbleibende Tage, Berufsschulhalbjahre, Meilensteine, Berichte und Tätigkeitsnotizen. |
| **Statistiken** | Notenverlauf, Notenverteilung, Anwesenheit, Lernzeit pro Woche, Aufgabenfluss, Prüfungsergebnisse – als Swift-Charts. |
| **Einstellungen** | Darstellung (Light/Dark/System, Akzentfarbe, Liquid Glass, Sidebar-Badges, Dock-Badge), Dashboard-Widgets, Benachrichtigungen, Formate (Datum, Uhrzeit, Noten), Schuldaten, Integrationen (WebUntis), Backups, Datenverwaltung, Über die App. |

### Übergreifend

- **WebUntis-Integration**: Verbindung mit Schule, Server, Benutzername und Passwort (Keychain), Schulsuche, Verbindungstest, Stundenplan- und Vertretungssynchronisation, automatischer Abgleich beim Start und im laufenden Betrieb, Offline-Cache, Trennen jederzeit.
- **Globale Suche** (⌘K): Fächer, Notizen, Aufgaben, Prüfungen, Dokumente, Karteikarten, Lehrkräfte, Termine – mit Sprung in den passenden Bereich.
- **Schnelleingabe** (⌥⌘N): natürliche Sprache, z. B. „HÜ Netzwerktechnik morgen 14:00 wichtig“, erkennt Typ (Aufgabe/Hausaufgabe/Notiz/Termin), Datum, Uhrzeit, Fach und Priorität.
- **Menüleisten-Widget**: nächster Schultag, offene Aufgaben, Schnellzugriff auf Dashboard und Schnelleingabe.
- **Dock-Badge**: Anzahl offener/überfälliger Aufgaben, abschaltbar.
- **Lokale Benachrichtigungen**: Abend-Erinnerung an den nächsten Schultag, fällige und überfällige Aufgaben – nur nach ausdrücklicher Freigabe.
- **Onboarding**: geführte Ersteinrichtung inklusive Fächerkatalog für Fachinformatiker:innen.
- **Backups**: automatisch (Intervall einstellbar) und manuell, Rotation, Wiederherstellung mit Sicherheitsbackup.
- **Import/Export**: vollständiges JSON-Backup, Noten-CSV, Dokumenten-Export.

---

## Tastaturkürzel

| Kürzel | Aktion |
|---|---|
| ⌘K | Globale Suche |
| ⌘N | Neue Aufgabe |
| ⇧⌘N | Neue Notiz |
| ⌥⌘N | Schnelleingabe (auch global über Carbon-Hotkey) |
| ⇧⌘B | Backup jetzt erstellen |
| ⌘0 | Dashboard |
| ⌘1 … ⌘9 | Bereiche 1–9 |
| ⌘, | Einstellungen |

---

## Daten & Speicherung

| Pfad | Inhalt |
|---|---|
| `~/Library/Application Support/SCHULWERK/schulwerk.json` | vollständiger Datenbestand (JSON, ISO-8601, lesbar formatiert, sortiert) |
| `…/SCHULWERK/Backups/` | automatische und manuelle Sicherungen (Rotation, mindestens 3 bleiben erhalten) |
| `…/SCHULWERK/Documents/` | importierte Dokumente |
| `…/SCHULWERK/Attachments/` | Notiz-Anhänge |

- **Autosave** ist entprellt und schreibt atomar (`Data.write(options: .atomic)`); beim Beenden und beim Wechsel in den Hintergrund wird zusätzlich sofort gespeichert.
- **Schema-Version** schützt vor dem Öffnen neuerer Datenstände; Importe werden validiert und lehnen beschädigte Dateien ab.
- Vor jedem Import, jeder Wiederherstellung und jedem Reset wird automatisch ein Backup angelegt.
- Es werden **keine Daten** an Server gesendet – außer den WebUntis-Anfragen, wenn die Integration aktiv verbunden ist. Es gibt keine Analytics, keine Accounts, keine Cloud-Abhängigkeit.
- Das **WebUntis-Passwort** liegt ausschließlich im macOS-Schlüsselbund. Exporte und Sicherungen enthalten weder Passwort noch Benutzername; nach dem Wiederherstellen ist eine erneute Anmeldung nötig.
- `SCHULWERK_DATA_DIR` überschreibt das Datenverzeichnis (nur für Entwicklung/QA gedacht).

---

## Projektstruktur

```
SCHULWERK.xcodeproj/          handgeschriebenes Projekt, shared Scheme
SCHULWERK/
├── App/                      App-Einstieg, Navigation, Sidebar, Commands,
│                             Quick Entry, globale Suche
├── Core/                     Modelle, Store, Queries, Rechenkerne, Demo-Daten
├── Design/                   Theme, Komponenten, Liquid-Glass-Umgebung
├── Integrations/WebUntis/    API-Client, Mapper, Sync-Engine, Keychain,
│                             Koordinator, Modelle
├── Features/
│   ├── Overview/             Dashboard, Kalender, Stundenplan, Schulwochen, Ferien
│   ├── Organisation/         Aufgaben, Hausaufgaben, Prüfungen, Noten,
│   │                         Anwesenheit, Klassenheft
│   ├── Learning/             Lernplaner, Karteikarten, Notizen, Wissen
│   ├── Resources/            Dokumente, PDF, Fächer, Lehrkräfte, Klasse, IT-Tools
│   ├── Training/             Ausbildungsfortschritt
│   ├── System/               Statistiken, Einstellungen
│   └── OnboardingView.swift
├── Assets.xcassets/          AppIcon (10 Größen) und AccentColor
└── SchulwerkTests/           67 Unit-Tests
```

Details zu Schichten, Datenfluss und Designsystem: [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md).
WebUntis-Schnittstellen, Mapping, Konfliktregeln und Grenzen: [`docs/WEBUNTIS.md`](docs/WEBUNTIS.md).

---

## Entwicklung

### Architektur in einem Absatz

`SchoolStore` ist ein `@Observable`-Objekt, das den gesamten `SchoolData`-Baum hält, Änderungen über `upsert`/`delete` kapselt und entprellt als JSON persistiert. Alle abgeleiteten Werte (nächster Schultag, offene Aufgaben, Durchschnitt, Fehlzeiten, Suche) liegen in `StoreQueries` und reinen Engines, nicht in den Views. Die Views bekommen den Store über die SwiftUI-Environment und lesen nur. Navigation läuft über `AppState` und `AppSection`; jede Section hat genau eine Detail-View. Das Designsystem (`SWPage`, `SWCard`, `SWBadge`, `SWStatTile`, `SWRing`, `SWEmptyState`, …) hält Abstände, Typografie und Farben konsistent.

### Neuen Bereich hinzufügen

1. Case in `AppSection` (`App/Navigation.swift`) ergänzen – Titel, Symbol, Gruppe, Tastaturkürzel.
2. View unter `Features/…` anlegen und in `DetailRouter` (`App/RootView.swift`) registrieren.
3. Sidebar-Gruppierung erfolgt automatisch über `AppSection.group`.
4. Wenn neue Daten nötig sind: Codable-Struct in `Core/Models*.swift`, Array in `SchoolData`, Query in `StoreQueries`, Test in `SchulwerkTests/CoreTests.swift`.

### Konventionen

- Deutsche UI-Texte, englische Typ- und Dateinamen.
- Keine Logik in Views, die testbar wäre; Rechenkerne bleiben frei von SwiftUI.
- Neue sichtbare Flächen nutzen die Designsystem-Komponenten und `SWSpacing`/`SWRadius`/`SWFont`.
- Persistenz nur über den Store, nie direkt auf die JSON-Datei.
- Tests mit temporären Verzeichnissen (`SchoolStore(directory:)`), nie mit echten Daten.

### Release bauen

```bash
./Scripts/build-app.sh
open dist/SCHULWERK.app
```

Das Skript baut `Release`, kopiert die App nach `dist/SCHULWERK.app` und signiert ad-hoc. Für eine Weitergabe außerhalb des eigenen Macs ist eine Developer-ID-Signierung und Notarisierung nötig (siehe offene Punkte).

---

## Offene Punkte & bewusste Grenzen

- **Keine Cloud-/iCloud-Synchronisierung.** Daten bleiben lokal auf einem Mac; Mehrgeräte-Sync ist nicht implementiert.
- **Keine App-Store-Distribution.** Die App ist ad-hoc signiert und nicht notarisiert; für andere Rechner ist Gatekeeper-Öffnen nötig. Sandbox ist deaktiviert, damit freie Datei-Importe und PDF-Speicherung ohne Security-Scoped-Bookmarks funktionieren.
- **PDF-Werkzeuge sind Lese- und Markierwerkzeuge** (Ansicht, Suche, Zoom, Lesezeichen, Markierungen). Zusammenführen, Teilen, Komprimieren oder Wasserzeichen sind nicht enthalten.
- **Benachrichtigungen sind lokal und optional.** Ohne erteilte Systemfreigabe erscheinen keine Hinweise.
- **Nur Deutsch.** Keine Lokalisierung, keine Sprachumschaltung.
- **Keine UI-/End-to-End-Tests.** Die 67 Tests decken Rechenkerne, Persistenz, Import/Export und die WebUntis-Integration mit Mocks ab; Interaktionen wurden manuell über Screenshots geprüft.
- **WebUntis ist eine Lese-Integration.** SCHULWERK schreibt nichts nach WebUntis. Der offizielle Vertretungsplan ist nicht für jedes Schulkonto freigegeben; dann werden Ausfälle und Vertretungstexte aus dem Stundenplan übernommen. Die nicht dokumentierte Mobile-API und die registrierungspflichtige Plattform-API werden bewusst nicht verwendet. Automatische Synchronisation läuft nur, solange die App geöffnet ist. Details: [`docs/WEBUNTIS.md`](docs/WEBUNTIS.md).
- **Markdown-Notizen sind Quelltext mit Vorschau**, kein Rich-Text-Editor.
- **Menüleisten-Widget ist ein `MenuBarExtra`**, kein WidgetKit-Widget für den Schreibtisch.
- **Demo-Daten** werden nur beim ersten Start in ein leeres Verzeichnis geschrieben; `--demo` überschreibt keine vorhandenen Daten.
- **Ein Nutzerprofil.** Keine Rollen, keine Freigaben, keine Mehrbenutzerverwaltung.

---

## Lizenz

Privates Projekt. Alle Rechte vorbehalten. © 2026 SCHULWERK.
