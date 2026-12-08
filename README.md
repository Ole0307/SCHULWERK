# SCHULWERK

Native macOS-App für Berufsschüler:innen – gebaut für den Alltag einer Ausbildung als Fachinformatiker:in für Systemintegration. Stundenplan, Noten, Prüfungen, Aufgaben, Anwesenheit, Lernplanung, Karteikarten, Notizen, Dokumente, IT-Werkzeuge und Ausbildungsfortschritt in einer ruhigen, schnellen Oberfläche. Optional mit echter WebUntis-Anbindung für Stundenplan und Vertretungen. Alle Daten bleiben lokal, ohne Konto, ohne Cloud.

![Plattform](https://img.shields.io/badge/macOS-15%2B-black) ![Swift](https://img.shields.io/badge/Swift-5-orange) ![Tests](https://img.shields.io/badge/Tests-189%20gr%C3%BCn-brightgreen)

---

## Auf einen Blick

- **25 Bereiche** in sechs Gruppen – jeder Bereich ist funktionsfähig, kein Platzhalter.
- **WebUntis-Integration**: echte Verbindung über die JSON-RPC-Schnittstelle, Stundenplan-, Vertretungs-, Prüfungs- und optionale Abwesenheitssynchronisation, Dashboard-Widget, Auto-Sync und Passwort im macOS-Schlüsselbund.
- **Lokale Persistenz** als atomar geschriebene JSON-Datei mit Autosave, Versionierung, Backups, Import und Export.
- **Eigene Rechenkerne** für Noten, Subnetting, Karteikarten (SM-2), Datumslogik, CSV und IT-Tools – unit-getestet.
- **Eigenes Designsystem** mit Liquid Glass (macOS 26) und Material-Fallback, Light/Dark, zehn Akzentfarben.
- **Systemintegration**: globale Suche, Schnelleingabe mit natürlicher Sprache, Menüleisten-Assistent mit Schnellnotiz, Dock-Badge, lokale Benachrichtigungen, Tastaturkürzel, Onboarding.
- **Unterrichtsassistent**: animierte, kontextbezogene Einblendungen bei Unterrichtsbeginn, Pause, Ende, Ausfall, Raum- und Lehrkraftwechsel – mit stabilen Ereignis-IDs, Dedupe, Ruhezeiten und nativen Mitteilungen im Hintergrund.
- **Intelligente Eingabe**: deutsche Sätze werden lokal zu Prüfung, Hausaufgabe, Aufgabe, Erinnerung, Lernaufgabe oder Notiz – inklusive Datumsinterpretation, Fachzuordnung, Vorschau vor dem Speichern und Duplikatschutz. Dazu ein kompakter, priorisierter Überblick offener Dinge auf dem Dashboard.
- **Betriebsmodi**: normal mit Dock und Menüleiste oder als reine Menüleisten-App im Hintergrund. Umschalten ohne Neustart, Hauptfenster schließen ohne Beenden, explizites Beenden über das Menüleistensymbol und optionaler Login-Start über `SMAppService`.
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

189 Unit-Tests in `SchulwerkTests/CoreTests.swift`, `SchulwerkTests/WebUntisTests.swift`, `SchulwerkTests/LessonEventTests.swift`, `SchulwerkTests/SmartEntryTests.swift`, `SchulwerkTests/AppBehaviorTests.swift`, `SchulwerkTests/SchoolDayProgressTests.swift`, `SchulwerkTests/DashboardSchoolDayTests.swift`, `SchulwerkTests/FlashcardStudyTests.swift` und `SchulwerkTests/HomeworkWorkflowTests.swift`, unter anderem:

- **Noten**: einfacher/gewichteter Schnitt, Ausschluss, Prozent- und Punktegrenzen, Zielnote, Trend, „Was brauche ich noch?“-Rechnung.
- **Subnetting**: /26, /24, /31, /32, Maskenparsing, ungültige Adressen, Binärdarstellung, Aufteilen, Präfix für Hostanzahl, IPv6-Kürzen/Expandieren.
- **Datum**: Wochentagsnummern, ISO-KW, nächster Schultag inkl. Ferien, Schultage zählen, Monatsraster, Zeitformat.
- **Karteikarten**: erster/zweiter Review, Fehlschlag-Reset, Intervallwachstum (SM-2); deckgebundene Lernsitzung mit Auswahl fälliger oder aller Karten, reproduzierbarer Mischung, leerem Deck und „keine Karten fällig“.
- **Persistenz**: vollständiger Roundtrip, Backup/Restore, Import/Export, Ablehnung ungültiger JSON, Schema-Schutz.
- **CSV**: Export/Import von Noten, Fehlerfälle, Quoting-Parser.
- **IT-Tools**: Basiskonverter, RAID, MAC-Format, JSON-Validierung, Regex, Passwortlängen.
- **WebUntis**: Server-Normalisierung, JSON-RPC-Transport und Cookie-Sitzung, Re-Authentifizierung, Fehlerabbildung, Stundenplan-/Vertretungs-/Prüfungs-/Abwesenheits-Mapping, Duplikaterkennung, Schutz manueller Daten, Offline-Verhalten, Persistenz, Keychain und Backup-Ausschluss.
- **Dashboard-Schultag**: laufende bzw. nächste Stunde mit Fortschritt und Restzeit, alle Folgestunden mit Pausen, Ausfälle und freie Tage – aus demselben effektiven Tagesplan wie die Menüleiste.
- **Menüleiste**: Zeitrahmen des Schultags (z. B. „09:50–15:00“) und Fortschritt vom Beginn der ersten bis zum Ende der letzten Unterrichtsstunde (inkl. Pausen und Freistunden, 0 % davor, 100 % danach, „Heute frei“ an unterrichtsfreien Tagen), laufende Stunde, Pause, Unterrichtsbeginn, Feierabend, nächster Schultag, Ausfälle und Schnellnotiz – mit festen Zeitpunkten getestet.
- **Hausaufgaben**: Anlegen, Abgeben, Abgabe zurücknehmen, Bearbeiten aller Felder, Statuswechsel und Persistenz über einen Neustart – inklusive bereits abgegebener Hausaufgaben.
- **Unterrichtsassistent**: Ereignisplanung aus dem Tagesplan inkl. Blockzusammenfassung, Pausen, Ausfälle, Raum-/Lehrkraftwechsel, stabile IDs, genau einmalige Auslösung, App-Start und Aufwachen mitten im Unterricht, Ruhezeiten und nachgemeldete Stundenplanänderungen.
- **Intelligente Eingabe**: Prüfungen, Klausuren, Hausaufgaben, Aufgaben, Erinnerungen, Lernaufgaben, Mitschriften und Unterrichtsinhalte aus realen deutschen Sätzen; relative und absolute Datumsangaben, Jahr-Ergänzung, Fachnamen und Kürzel, Kontextübernahme nur im Unterricht, Mehrdeutigkeits-Alternativen, Duplikatschutz und Dashboard-Priorisierung. Die Menüleiste nutzt denselben Parser wie die globale Schnellaufnahme.
- **App-Verhalten**: rückwärtskompatible Einstellungen für Hintergrundmodus, Hintergrundsynchronisation, Sync-Anzeige und Fensterschließen; Login-Start mit Statusanzeige und Registrierung/Abmeldung über `SMAppService`.

Die Tests laufen gegen die Rechenkerne und den Store mit temporären Verzeichnissen – nie gegen die echten Nutzerdaten. Die WebUntis-Tests verwenden Mock-Antworten und benötigen keine Zugangsdaten; zusätzlich wurde der Client einmalig mit den echten Schulzugangsdaten geprüft (Ergebnisse je Methode in [`docs/WEBUNTIS.md`](docs/WEBUNTIS.md), Abschnitt 9.1).

---

## Funktionsbereiche

### Übersicht

| Bereich | Funktionen |
|---|---|
| **Dashboard** | Begrüßung mit Ausbildungsfortschritt, Kennzahlen (nächster Schultag, nächste Prüfung, offene Aufgaben, Durchschnitt), Karte „Dein Schultag“ mit laufender und nächster Stunde, konfigurierbare Widgets inkl. WebUntis, Mitteilungen, Schnellaktionen. |
| **Kalender** | Monats-, Wochen- und Tagesansicht; Unterricht, Prüfungen, Aufgaben, Termine und Ferien zusammengeführt; WebUntis-Stunden als externe Einträge; Tagesübersicht; Termine anlegen und bearbeiten. |
| **Stundenplan** | Wochenraster mit Zeitachse, Drag & Drop zwischen Tagen, Block-/Vertretungs-/Entfallstunden, Duplizieren, Löschen, Raum- und Lehrkraftanzeige, „Jetzt“-Linie, Tages-/Wochen-/Monatsmodus; synchronisierte WebUntis-Stunden sind gekennzeichnet. |
| **Vertretungen** | Vertretungsplan aus WebUntis: Ausfälle, Vertretungen, Raum- und Lehrkraftwechsel, Verschiebungen, zusätzliche Stunden; Filter nach Zeitraum und Art, „Neu“-Markierung, Erkennungszeitpunkt, Offline-Ansicht. |
| **Schulwochen** | Kalenderwochen mit den tatsächlichen Berufsschultagen aus WebUntis, Stunden, Entfall, Ferien, automatisch erkannten Schulblöcken, Lehrjahresfortschritt und Rückschau. |
| **Ferien & Feiertage** | Ferien, Feiertage und schulfreie Tage pflegen, Zeiträume und Countdown, Auswirkung auf den nächsten Schultag. |

### Organisation

| Bereich | Funktionen |
|---|---|
| **Aufgaben** | Status (offen/läuft/erledigt), Priorität, Fälligkeit, Fach, Wiederholung, Filter, Sortierung, Überfällig-Ansicht, Schnellanlage. |
| **Hausaufgaben** | Hausaufgaben getrennt von allgemeinen Aufgaben, mit Fach, Fälligkeit und Erledigt-Status; Abgabe zurücknehmen und jederzeit bearbeiten, auch nach dem Abgeben; erscheinen im Dashboard und Kalender. |
| **Prüfungen** | Klassenarbeiten, Prüfungen, Präsentationen und Projekte; Datum, Raum, Gewichtung, Ergebnis, Countdown, Vorbereitungsstatus. |
| **Noten** | Noten erfassen (schriftlich/mündlich/Test/Projekt/…), Gewichtung, Ausschluss, Lehrjahres- und Gesamtschnitt, Zielnoten-Rechner, Trend, Verteilung, CSV-Export/-Import. |
| **Anwesenheit** | Anwesenheitsstatus je Unterrichtstag (anwesend, entschuldigt, unentschuldigt, verspätet, befreit, entfallen), Fehlzeitenquote, Verlauf. |
| **Klassenheft** | Unterrichtsinhalte, Hausaufgaben und Bemerkungen pro Stunde dokumentieren und durchsuchen. |

### Lernen

| Bereich | Funktionen |
|---|---|
| **Lernplaner** | Lern-Sessions planen, Fach und Dauer festlegen, Wochenpensum und erledigte Zeit verfolgen. |
| **Karteikarten** | Stapel pro Fach, Karten anlegen/bearbeiten, SM-2-Wiederholungsplanung, Fälligkeitszähler, direkter Lernstart mit fälligen oder allen Karten, Lernmodus mit Bewertung. |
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
| **Einstellungen** | Darstellung (Light/Dark/System, Akzentfarbe, Liquid Glass, Sidebar-Badges, Dock-Badge), Dashboard-Widgets, Benachrichtigungen, Formate (Datum, Uhrzeit, Noten), Schuldaten, Integrationen (WebUntis mit Bereichen für Stundenplan, Vertretungen, Prüfungen und Abwesenheiten), Backups, Datenverwaltung, Über die App. |

### Übergreifend

- **WebUntis-Integration**: Verbindung mit Schule, Server, Benutzername und Passwort (Keychain), Schulsuche, Verbindungstest, Stundenplan-, Vertretungs-, Prüfungs- und optionale Abwesenheitssynchronisation, automatischer Abgleich beim Start und im laufenden Betrieb, Offline-Cache, Trennen jederzeit.
- **Globale Suche** (⌘K): Fächer, Notizen, Aufgaben, Prüfungen, Dokumente, Karteikarten, Lehrkräfte, Termine – mit Sprung in den passenden Bereich.
- **Schnelleingabe** (⌥⌘N): natürliche Sprache, z. B. „HÜ Netzwerktechnik morgen 14:00 wichtig“, erkennt Typ (Aufgabe/Hausaufgabe/Notiz/Termin), Datum, Uhrzeit, Fach und Priorität.
- **Menüleisten-Assistent**: Zeitrahmen des Schultags (z. B. „09:50–15:00“) und Schultagfortschritt im Ring (erste bis letzte Unterrichtsstunde, inkl. Pausen; vor/nach dem Unterricht 0/100 %, an freien Tagen „Heute frei“; aktualisiert alle 30 Sekunden), laufende Stunde mit Restzeit, Pause bis zur nächsten Stunde, Feierabend, nächster Schultag, hervorgehobene Vertretungen, offene Aufgaben/Prüfungen sowie kontextbezogene Schnellnotizen. Bei laufendem Unterricht werden Fach, Lehrkraft, Raum, Stunde und Datum automatisch übernommen; die Notiz landet mit Kategorie (Mitschrift, Unterrichtsinhalt, Aufgabe, Prüfungsvorbereitung, Hinweis) und optionalem Stundenbezug im bestehenden Notizsystem. Dazu Schnellaufgabe, allgemeine Notiz und Fachaktionen (Fachnotizen öffnen, Prüfungsstoff vormerken). Aktualisiert sich alle 30 Sekunden.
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
└── SchulwerkTests/           189 Unit-Tests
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

Aktuelle Version: **1.1.0 (Build 2)**.

```bash
./Scripts/build-app.sh
open dist/SCHULWERK.app
```

Das Skript baut `Release`, kopiert die App nach `dist/SCHULWERK.app` und signiert ad-hoc.

### DMG bauen

```bash
./Scripts/create-dmg.sh
```

Das Skript verwendet die Release-App aus `dist/SCHULWERK.app`, prüft Version, Bundle-ID, Signatur und Release-Hooks und erstellt `dist/SCHULWERK-1.1.0.dmg` samt SHA-256-Datei. Es überschreibt niemals die alte `SCHULWERK-1.0.1.dmg`. Die DMG ist ad-hoc signiert und **nicht notarisiert**; auf anderen Macs kann Gatekeeper eine Sicherheitswarnung anzeigen. Die App muss dort bewusst über „Öffnen“ bzw. Systemeinstellungen → Datenschutz & Sicherheit freigegeben werden. Eine Developer-ID-Signierung und Notarisierung sind für dieses Projekt nicht eingerichtet und werden nicht vorausgesetzt.

---

## Offene Punkte & bewusste Grenzen

- **Keine Cloud-/iCloud-Synchronisierung.** Daten bleiben lokal auf einem Mac; Mehrgeräte-Sync ist nicht implementiert.
- **Keine App-Store-Distribution.** Die App ist ad-hoc signiert und nicht notarisiert; für andere Rechner ist Gatekeeper-Öffnen nötig. Sandbox ist deaktiviert, damit freie Datei-Importe und PDF-Speicherung ohne Security-Scoped-Bookmarks funktionieren.
- **PDF-Werkzeuge sind Lese- und Markierwerkzeuge** (Ansicht, Suche, Zoom, Lesezeichen, Markierungen). Zusammenführen, Teilen, Komprimieren oder Wasserzeichen sind nicht enthalten.
- **Benachrichtigungen sind lokal und optional.** Ohne erteilte Systemfreigabe erscheinen keine Hinweise.
- **Nur Deutsch.** Keine Lokalisierung, keine Sprachumschaltung.
- **Keine UI-/End-to-End-Tests im Testtarget.** Die 189 Tests decken Rechenkerne, Persistenz, Import/Export, die Lehrjahr-/Blocklogik, kontextbezogene Schnellnotizen, den Unterrichtsassistenten, die intelligente Eingabe samt Dashboard-Priorisierung, das App-Verhalten und die WebUntis-Integration mit Mocks sowie echten Serverantworten ab. Zusätzlich wurden das echte Menüleisten-Popup, die Einstellungen, das Dashboard inklusive der Schultag-Karte, Aufgaben, Prüfungen, Notizen und beide Betriebsmodi über Screenshots und App-Testhooks auf macOS geprüft. Wegen fehlender Bedienungshilfen-Freigabe wurden Klicks im Popup nicht per Maus, sondern über denselben UI-Pfad programmatisch ausgelöst.
- **Grenzen der Hintergrundprüfung.** Login-Start wurde über `SMAppService` registriert und wieder abgemeldet, aber nicht über einen echten Logout getestet. Ruhezustand wurde über `NSWorkspace.didWakeNotification` simuliert, nicht durch tatsächliches Schlafen des Macs. Die WebUntis-Synchronisation wurde mit Demo-Daten und laufendem Hintergrund-Loop geprüft; ein echter Serverabgleich benötigt konfigurierte Zugangsdaten.
- **WebUntis ist eine Lese-Integration.** SCHULWERK schreibt nichts nach WebUntis. Vertretungsplan, Prüfungen und Abwesenheiten sind berechtigungsabhängig; nicht freigegebene Bereiche werden übersprungen und transparent ausgewiesen. Die nicht dokumentierte Mobile-API und die registrierungspflichtige Plattform-API werden bewusst nicht verwendet. Automatische Synchronisation läuft nur, solange die App geöffnet ist. Details: [`docs/WEBUNTIS.md`](docs/WEBUNTIS.md).
- **Markdown-Notizen sind Quelltext mit Vorschau**, kein Rich-Text-Editor.
- **Menüleisten-Widget ist ein `MenuBarExtra`**, kein WidgetKit-Widget für den Schreibtisch.
- **Demo-Daten** werden nur beim ersten Start in ein leeres Verzeichnis geschrieben; `--demo` überschreibt keine vorhandenen Daten.
- **Ein Nutzerprofil.** Keine Rollen, keine Freigaben, keine Mehrbenutzerverwaltung.

---

## Lizenz

Privates Projekt. Alle Rechte vorbehalten. © 2026 SCHULWERK.
