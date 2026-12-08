# Architektur

SCHULWERK ist eine native SwiftUI-App ohne externe Abhängigkeiten. Ziel der Architektur ist, Fachlogik testbar zu halten, Persistenz jederzeit nachvollziehbar zu machen und die Oberfläche dünn zu halten.

## Schichten

```
┌──────────────────────────────────────────────┐
│ Views (Features/, App/)                      │
│  lesen Store & Queries, senden Intents       │
├──────────────────────────────────────────────┤
│ AppState (Navigation, Toasts, Sheet-Steuerung)│
├──────────────────────────────────────────────┤
│ SchoolStore (@Observable)                    │
│  hält SchoolData, mutiert, persistiert       │
├──────────────────────────────────────────────┤
│ Queries & Engines                            │
│  StoreQueries, Grading, SubnetCalculator,    │
│  FlashcardEngine, DateKit, CSVService, …     │
├──────────────────────────────────────────────┤
│ Integrationen                                │
│  WebUntisClient (JSON-RPC), Mapper,          │
│  SyncEngine, Coordinator, Keychain,          │
│  MenuBarTimeline                             │
├──────────────────────────────────────────────┤
│ Modelle (Codable, Hashable, Identifiable)    │
│  SchoolData → Subjects, Teachers, Lessons,   │
│  Grades, Exams, Assignments, Notes, …        │
└──────────────────────────────────────────────┘
```

Es gibt keine ViewModels im klassischen Sinn: Die Views beobachten den Store direkt über `@Environment(SchoolStore.self)`. Das funktioniert, weil der Store nur an wenigen, klar benannten Stellen mutiert wird und alle abgeleiteten Werte in `StoreQueries` oder reinen Engines liegen.

## Datenmodell

`SchoolData` ist die Wurzel und enthält alle Entitäten als Arrays sowie `Settings` und `StudentProfile`:

- **Stammdaten**: `StudentProfile`, `Training`, `SchoolTerm`, `Subject`, `Teacher`, `SchoolClass`, `Lesson`, `TimetableSettings` – `Lesson` trägt zusätzlich Herkunft (`EntryOrigin`), externe ID, Datum, Gruppe, Klasse und Synchronisationszeit; `Subject`/`Teacher` optionale WebUntis-IDs
- **Leistung**: `Grade`, `Exam`, `Assignment` (Aufgabe und Hausaufgabe), `AttendanceRecord`, `ClassBookEntry`
- **Lernen**: `StudySession`, `FlashcardDeck`/`Flashcard`, `Note`, `KnowledgeArticle`
- **Ressourcen**: `DocumentRecord`, `PDFBookmark`-Metadaten
- **Organisation**: `CalendarEvent`, `Holiday`, `Milestone`, `Notice`, `ActivityLogEntry`, `DashboardConfig`
- **Integration**: `WebUntisState` (Verbindung ohne Passwort, Optionen, Status, Vertretungen, Verlauf) als optionales Feld in `SchoolData`

Alle Typen sind `Codable`, `Identifiable` und `Hashable`; IDs sind `UUID`. Beziehungen laufen über IDs, nicht über Objektgraphen. Das hält die JSON-Datei flach, robust und diffbar.

`SchoolData` trägt eine `schemaVersion`. Beim Laden wird ein neuerer Stand abgelehnt, ältere Stände werden mit Defaults ergänzt (Codable-Decoding mit Default-Werten).

## Persistenz

`SchoolStore` (Core/SchoolStore.swift):

1. **Laden** beim Init aus `schulwerk.json`; schlägt das fehl und ist `--demo` gesetzt, werden `SampleData` erzeugt. Sonst startet ein leeres Profil und das Onboarding.
2. **Mutieren** ausschließlich über `upsert(_:in:)`, `delete(id:from:)`, `update(_:)` und fachliche Methoden. Jede Änderung läuft auf dem Main Actor und markiert den Store als geändert.
3. **Autosave** ist entprellt (`DispatchWorkItem`), schreibt atomar und setzt `lastSavedAt`. `flush()` erzwingt das Speichern (App-Beenden, `scenePhase`).
4. **Backups** sind vollständige JSON-Kopien mit Zeitstempel und Label. Rotation über `backupRetention` (mindestens 3). Vor Restore/Import/Reset wird automatisch gesichert.
5. **Import/Export** validieren das Schema, erzeugen bei Fehlern eine typisierte `StoreError`-Meldung und lassen den aktuellen Stand unangetastet.

Das Datenverzeichnis ist standardmäßig `~/Library/Application Support/SCHULWERK`; `SCHULWERK_DATA_DIR` überschreibt es für Tests und Demo. Anhänge und Dokumente liegen als Dateien daneben, die JSON-Datei enthält nur Metadaten und relative Pfade.

## Rechenkerne

| Datei | Verantwortung |
|---|---|
| `Grading.swift` | Notenpunkte, Prozent→Note (diskret), gewichteter Schnitt, Zielnoten, Trend, Auswirkungen |
| `SubnetCalculator.swift` | IPv4-Parsing, Masken, Netz/Broadcast/Hostbereich, Aufteilen, Präfixsuche, IPv6-Normalisierung |
| `DateKit.swift` | Kalenderwoche, Schultage, Feiertage, Monatsraster, Formatierung, Datumsarithmetik |
| `FlashcardEngine.swift` | SM-2: Intervalle, Ease-Faktor, Fehlschlag-Reset, Fälligkeit |
| `CSVService.swift` | RFC-nahes Quoting, Noten-Export/-Import mit Validierung |
| `ITToolbox.swift` | Basiskonverter, RAID, MAC, JSON, Regex, Passwort, Größen/Datenraten |
| `SearchService.swift` | bereichsübergreifende Suche mit Treffertypen und Sprungzielen |
| `StoreQueries.swift` | abgeleitete Sichten: nächster Schultag, offene Aufgaben, Durchschnitt, Fehlzeiten, Kalendereinträge, Dashboard-Kennzahlen, WebUntis-Abfragen |
| `Integrations/WebUntis/*` | JSON-RPC-Client, Schuldiscovery, reiner Mapper, Sync-Engine, Keychain, Koordinator |

Die Kerne importieren kein SwiftUI und sind vollständig unit-getestet. Die WebUntis-Schicht ist modular getrennt: Transport (`WebUntisClient`), Abbildung (`WebUntisMapper`), Zusammenführung (`WebUntisSyncEngine`), Lebenszyklus (`WebUntisCoordinator`). Tests ersetzen den Transport durch eine Mock-Implementierung bzw. einen `URLProtocol`.

## WebUntis-Integration

1. Der `WebUntisCoordinator` liest die Konfiguration aus `SchoolData.webUntis`, holt das Passwort aus dem Schlüsselbund und erzeugt einen `WebUntisClient`.
2. Der Client meldet sich per `authenticate` an, hält die `JSESSIONID` nur im Speicher und ruft `getTimetable` sowie `getSubstitutions` ab.
3. `WebUntisMapper` bildet Perioden, Vertretungen, Prüfungen und Abwesenheiten auf `Lesson`, `WebUntisChange`, `Exam` bzw. `AttendanceRecord` ab. Importierte Daten sind datiert und deterministisch identifiziert.
4. `WebUntisSyncEngine` ersetzt ausschließlich Einträge mit `origin == .webUntis` im jeweiligen Fenster, erkennt Duplikate gegen manuelle Einträge und führt Vertretungen mit `firstSeenAt`/`isNew` zusammen. Jeder Bereich (Stundenplan, Vertretungen, Prüfungen, Abwesenheiten) ist einzeln schaltbar; Fehler eines optionalen Bereichs lassen dessen lokale Daten unverändert.
5. `StoreQueries.lessons(on:)` wendet Ausfälle und Raumwechsel auf den tatsächlichen Tagesplan an; `MenuBarTimeline` berechnet daraus laufende Stunde, Pause, Feierabend und nächsten Unterricht.
6. Der Koordinator plant die Automatik (Start, Intervall, Rückkehr in die App), liest den Schlüsselbund nie auf dem Main-Thread und schreibt Status, Verlauf und Fehler in den Store.

Details: [`WEBUNTIS.md`](WEBUNTIS.md). Das ist die Grundlage dafür, dass die Tests ohne laufende App und ohne UI laufen.

## Navigation und App-Lebenszyklus

- `AppState` hält `section: AppSection`, Suche, Toasts und Sheet-Zustände.
- `AppSection` ist die einzige Quelle für Titel, Symbol, Gruppe und Tastaturkürzel. Sidebar und `DetailRouter` leiten daraus ab.
- `RootView` zeigt Sidebar + Detail; `DetailRouter` mappt Section → View.
- `SchulwerkApp` deklariert `WindowGroup`, das Quick-Entry-Fenster, `MenuBarExtra` und `Settings`. Ein `AppDelegate` registriert den globalen Carbon-Hotkey ⌥⌘N und öffnet die Schnelleingabe.
- `scenePhase` und `NSApplication.willTerminateNotification` lösen `flush()` aus.
- `NotificationService` plant lokale Benachrichtigungen (Abend vor Schultag, fällige/überfällige Aufgaben) und fragt die Freigabe nur auf Wunsch an.

## Designsystem

`Design/Theme.swift` und `Design/Components.swift` definieren:

- **Farben**: `Color.swSurface`, `swSurfaceAlt`, `swStroke`, `swBackground`, Akzentfarben; semantische Notenfarben.
- **Typografie**: `SWFont` (display, title, heading, body, caption, tiny, mono) mit optischer Größe und Tracking.
- **Räume**: `SWSpacing` (xxs…xl), `SWRadius` (sm…xl).
- **Komponenten**: `SWPage`, `SWCard`, `SWBadge`, `SWGradeBadge`, `SWStatTile`, `SWRing`, `SWEmptyState`, `SWFilterChip`, `SWIconButton`, Button-Styles.
- **Liquid Glass**: `glassEffect` auf macOS 26, sonst `.ultraThinMaterial`; abschaltbar über `usesLiquidGlass`.

Die Screens komponieren nur diese Bausteine. Dadurch bleiben Light/Dark, Kontraste und Abstände konsistent, und ein Stilwechsel ist zentral möglich.

## Tests

`SchulwerkTests/CoreTests.swift` und `SchulwerkTests/WebUntisTests.swift` nutzen XCTest (75 Tests). Persistenz-Tests erzeugen einen `SchoolStore(directory: temp)` und löschen das Verzeichnis wieder. WebUntis-Tests verwenden Mock-APIs und `URLProtocol`; sie benötigen keine echten Zugangsdaten. Es gibt keine UI-Tests; die visuelle Prüfung erfolgt über Screenshots der laufenden App mit `--demo` und `SCHULWERK_SECTION`.

## Entscheidungen und Alternativen

- **JSON statt SwiftData**: SwiftData wäre bequemer, aber schwerer zu inspizieren, zu versionieren und in Tests zu isolieren. Die eigene JSON-Schicht liefert lesbare Backups, Import/Export und Schema-Kontrolle bei überschaubarem Umfang.
- **Store statt Redux/TCA**: Der Datenbestand ist klein und lokal; ein zentraler `@Observable`-Store mit klaren Mutationsmethoden ist ausreichend und näher an SwiftUI.
- **Ad-hoc-Signierung, Sandbox aus**: Für lokale Nutzung ohne Entwicklerkonto. Der Preis ist fehlende Notarisierung und keine App-Store-Abgabe.
- **Keine externen Pakete**: Geringe Angriffsfläche, reproduzierbare Builds, keine Auflösungsprobleme.
