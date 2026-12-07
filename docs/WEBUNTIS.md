# WebUntis-Integration

SCHULWERK verbindet sich direkt mit dem WebUntis-Konto der Schule, synchronisiert
Stundenplan und Vertretungen und führt beides mit den lokalen Daten zusammen.
Dieses Dokument beschreibt die verwendeten Schnittstellen, das Datenmodell, die
Konfliktregeln, die Sicherheit und die tatsächlichen Grenzen.

---

## 1. Funktionsumfang

| Funktion | Umsetzung |
|---|---|
| Verbindung | Einstellungen → Integrationen → WebUntis; Schul-Login, Server, Benutzername, Passwort |
| Schulsuche | Suchdienst von WebUntis, übernimmt Server und Loginname; manuelle Eingabe bleibt möglich |
| Verbindung testen | Anmeldung plus kleiner Stundenplanabruf, ohne Zugangsdaten zu speichern |
| Stundenplan | vollständiger Zeitraum inkl. Fach, Lehrkraft, Raum, Klasse, Gruppe, Datum, Beginn, Ende |
| Regel- und Abweichungsstunden | jede Stunde ist datiert; Ausfälle, Vertretungen, Verschiebungen, Blockunterricht werden übernommen |
| Vertretungsplan | offizieller `getSubstitutions`-Abruf, gefiltert auf die eigene Klasse |
| Automatik | beim Start, regelmäßig im Hintergrund (solange die App läuft), jederzeit manuell |
| Dashboard | eigenes Widget mit nächster Stunde, heutigen Änderungen und Synchronisationsstatus |
| Kalender | WebUntis-Stunden erscheinen als externe Einträge mit eigener Kennzeichnung |
| Verbindung trennen | löscht das Passwort aus dem Schlüsselbund; synchronisierte Daten bleiben lokal |
| Offline | alle importierten Daten bleiben lesbar; Fehler überschreiben nichts |

---

## 2. Schnittstellenanalyse

### 2.1 Verwendet: WebUntis JSON-RPC 2.0

Die Integration nutzt die von Untis dokumentierte JSON-RPC-Schnittstelle
(Spec „WebUntis JSON-RPC API“, 20.09.2018), die auf den Schulservern unter

```
POST https://<server>.webuntis.com/WebUntis/jsonrpc.do?school=<loginname>
Content-Type: application/json
```

bereitsteht. Sie ist stabil, wird von vielen WebUntis-Clients verwendet und
benötigt keine Registrierung einer Plattform-App.

Verwendete Methoden:

| Methode | Zweck | Parameter |
|---|---|---|
| `authenticate` | Anmeldung, Sitzung | `user`, `password`, `client` |
| `getTimetable` | Stundenplan eines Elements | `options` mit `element`, `startDate`, `endDate`, Feldlisten und `show…`-Flags |
| `getSubstitutions` | offizieller Vertretungsplan | `startDate`, `endDate`, `departmentId: 0` |
| `logout` | Sitzung freigeben | `{}` |

Die Optionen werden zuerst unter `options` gesendet. Manche Server erwarten sie
direkt auf oberster Ebene; in diesem Fall wiederholt der Client den Aufruf
einmal in der flachen Form.

### 2.2 Nicht verwendet: Platform-/Data-APIs

`https://api.webuntis.com` (developer.untis.com) bietet moderne Leseschnittstellen
für Stundenplan, Abwesenheiten, Prüfungen und Räume. Sie setzt eine **genehmigte
Plattform-Anwendung** mit Registrierung und eigenen Zugangsdaten voraus. Für ein
persönliches macOS-Programm ohne Plattformvertrag ist dieser Weg nicht verfügbar.
SCHULWERK verwendet ihn daher nicht und erfindet keine Ersatzdaten.

### 2.3 Nicht verwendet: mobile App-API

Die offizielle Untis-Mobile-App nutzt eigene Endpunkte
(`mobile.webuntis.com/ms/...`) und ein pro Schule ausgegebenes App-Secret. Diese
Schnittstelle ist nicht öffentlich dokumentiert, an die App gebunden und ihre
Nutzung würde eine Umgehung der vorgesehenen Authentifizierung bedeuten.
SCHULWERK verzichtet bewusst darauf.

**Praktische Folge:** Funktionen, die ausschließlich in der mobilen App
verfügbar sind (z. B. bestimmte Benachrichtigungs- oder Messenger-Funktionen),
stehen nicht zur Verfügung. Stundenplan und Vertretungen sind über die
JSON-RPC-Schnittstelle verfügbar, sofern die Schule sie für das Konto freigibt.

### 2.4 Schulsuche

Die Suche nutzt den von den WebUntis-Apps verwendeten Schulverzeichnisdienst:

```
POST https://schoolsearch.webuntis.com/schoolquery2
{ "method": "searchSchool", "params": [{ "schoolid": 0, "search": "…" }] }
```

Der Dienst ist nicht Teil der veröffentlichten JSON-RPC-Spezifikation. Fällt er
aus oder liefert er keine Treffer, können Server und Loginname jederzeit manuell
eingetragen werden; die Verbindung selbst ist davon unabhängig.

### 2.5 Formate und Eigenheiten

- Datum: `YYYYMMDD` als Zahl oder Zeichenkette.
- Uhrzeit: `Hmm`/`HHMM` (z. B. `800`, `1345`); wird zu Minuten seit Mitternacht
  normalisiert.
- Elementtypen: `1` Klasse, `2` Lehrkraft, `4` Raum, `5` Schüler:in.
- Fehler kommen entweder als JSON-RPC-`error` oder als `result` mit negativem
  `code`. Beides wird ausgewertet.
- `-8509` = Sitzung ungültig, `-8520`/`-8504` = Anmeldung oder Berechtigung.
- Farbleere Felder werden weggelassen, nicht als `null` geliefert.

---

## 3. Anmeldung und Sitzungen

1. Serveradresse wird normalisiert: `mese` → `https://mese.webuntis.com`.
   **HTTP wird abgelehnt**, es wird immer HTTPS verwendet.
2. `authenticate` liefert `sessionId`, `personType`, `personId` und optional
   `klasseId`.
3. Die Sitzung wird als `JSESSIONID`-Cookie **nur im Speicher** gehalten
   (`URLSessionConfiguration.ephemeral`, Cookies werden manuell gesetzt).
4. Jede Synchronisation meldet sich neu an und ruft am Ende `logout` auf. Es gibt
   keine dauerhaft gespeicherte Serversitzung.
5. Läuft eine Sitzung während eines Abrufs ab (`-8509`), wird genau einmal neu
   angemeldet und der Aufruf wiederholt. Schlägt auch das fehl, endet der Vorgang
   mit einer verständlichen Meldung.
6. Bei jeder Synchronisation werden höchstens drei Anfragen ausgelöst
   (Anmeldung, Stundenplan, Vertretungen).

---

## 4. Synchronisation

### 4.1 Zeitraum und Element

- Zeitfenster: **3 Wochen vor** bis **12 Wochen nach** der aktuellen Woche.
- Element: bevorzugt die Klasse (`klasseId`, Typ 1), sonst die Person
  (Schüler:in Typ 5, Lehrkraft Typ 2).
- Ältere bereits importierte Stunden außerhalb des Fensters bleiben erhalten.

### 4.2 Abbildung

| WebUntis | SCHULWERK |
|---|---|
| `su` | `Subject` (Name = Langname, Kürzel = Kurzname, Farbe aus Palette) |
| `te` | `Teacher` (Name, Kürzel) |
| `ro.name` | `Lesson.room` |
| `kl` | `Lesson.className` |
| `sg` | `Lesson.studentGroup` |
| `date`, `startTime`, `endTime` | `Lesson.date`, `startMinutes`, `endMinutes`, `weekday` |
| `code = cancelled` | `LessonKind.cancelled`, zusätzlich Vertretungseintrag |
| `code = irregular` / `substText` | `LessonKind.substitution` |
| `lstext`/`lstype` mit „Block“ | `LessonKind.block` |
| `substText`, `info`, `lstext` | `Lesson.note` |

Jede importierte Stunde ist datiert (`date != nil`) und erscheint nur an ihrem
tatsächlichen Tag. Der reguläre Stundenplan wird dadurch nicht künstlich
wiederholt. Fächer und Lehrkräfte werden über ihre WebUntis-ID wiederverwendet
und nur einmal angelegt; vorhandene gleichnamige Einträge werden erkannt.

### 4.3 Duplikate und Konflikte

- Importierte Stunden tragen eine deterministische UUID aus ihrer WebUntis-
  Identität (Lesson-ID, Datum, Zeit, Fach). Wiederholte Synchronisationen
  erzeugen keine Duplikate.
- Beim Aktualisieren werden **nur** Einträge mit `origin == .webUntis` im
  synchronisierten Zeitfenster ersetzt.
- Eine manuelle wöchentliche Stunde mit gleichem Wochentag, gleicher Zeit und
  gleichem Fach verhindert den Import der passenden WebUntis-Stunde
  (`lessonsSkippedAsDuplicates`).
- Wird eine importierte Stunde in SCHULWERK bearbeitet, verschoben oder
  dupliziert, wird sie zu einer **lokalen** Stunde (`origin = .manual`,
  `externalID = nil`, `date = nil`). Die nächste Synchronisation überschreibt sie
  nicht mehr.
- Löschen einer importierten Stunde wirkt lokal; beim nächsten Abgleich kann sie
  erneut erscheinen. Das Löschen wird in der Oberfläche entsprechend erklärt.

### 4.4 Vertretungsplan

`getSubstitutions` liefert Ausfälle, Vertretungen, Raum- und Lehrkraftwechsel,
Verschiebungen und zusätzliche Stunden. Die Einträge werden auf die eigene
Klasse gefiltert (Einträge ohne Klassenangabe bleiben erhalten). Jeder Eintrag
erhält:

- eine stabile Kennung,
- `firstSeenAt` (erstmals erkannt) und `lastSeenAt`,
- ein `isNew`-Kennzeichen,
- eine Quelle (`Vertretungsplan` oder `Stundenplan`).

Neue Einträge erscheinen im Dashboard mit „Neu“, in der Seitenleiste als Zähler
und in der Vertretungsübersicht. Verschwindet eine Meldung aus dem offiziellen
Plan, wird sie beim nächsten Abruf entfernt; die letzten 14 Tage bleiben als
nachvollziehbarer Verlauf erhalten.

**Berechtigungen:** Viele Schulen geben den Vertretungsplan nicht für
Schülerkonten frei. Dann meldet WebUntis einen Berechtigungsfehler. SCHULWERK
bricht die Synchronisation nicht ab, sondern übernimmt Ausfälle und
Vertretungstexte aus den `code`-/`substText`-Feldern des Stundenplans. Die
Oberfläche kennzeichnet diese Quelle ausdrücklich als „aus Stundenplan“. Es
werden dabei keine Daten erfunden: nur Felder, die WebUntis tatsächlich liefert.

### 4.5 Automatik

- Standard: beim App-Start synchronisieren, danach alle **15 Minuten**.
- Intervall wählbar: 5, 10, 15, 30, 60 oder 120 Minuten (Minimum 5).
- Manuelle Synchronisation ist jederzeit möglich; ein 8-Sekunden-Schutz
  verhindert unbeabsichtigtes Mehrfach-Auslösen.
- macOS beendet die App nicht im Hintergrund weiter. Die Automatik läuft,
  **solange SCHULWERK geöffnet ist**; das steht so in den Einstellungen. Beim
  Zurückkehren in die App wird bei Fälligkeit sofort abgeglichen.
- Die App bleibt vollständig nutzbar, wenn kein Netz vorhanden ist.

---

## 5. Datenmodell und Herkunft

`Lesson` wurde erweitert um:

```swift
var date: Date?              // konkreter Tag (WebUntis), nil = wöchentlich
var origin: EntryOrigin      // .manual oder .webUntis
var externalID: String?      // stabile WebUntis-Identität
var studentGroup: String     // Unterrichtsgruppe
var className: String        // Klasse
var lastSyncedAt: Date?
```

`Subject` und `Teacher` tragen optional `externalID` und `lastSyncedAt`.
`SchoolData.webUntis` (optional, abwärtskompatibel) hält:

- Zugang ohne Passwort (Server, Schule, Benutzername, Personen-/Klassen-IDs),
- Synchronisationsoptionen und -status,
- letzte und nächste Synchronisation, Fehler, Verlauf,
- Vertretungsliste mit Herkunft und Erkennungszeitpunkt,
- Zeitfenster des letzten Imports.

Ältere JSON-Dateien bleiben lesbar: fehlende Felder werden mit neutralen Werten
dekodiert (`Lesson` hat dafür ein eigenes `init(from:)`).

---

## 6. Sicherheit

| Anforderung | Umsetzung |
|---|---|
| Kein Klartextpasswort | ausschließlich macOS-Schlüsselbund (`kSecClassGenericPassword`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) |
| Keine Passwörter in Logs | es gibt keine Log-Ausgabe von Zugangsdaten; Fehlertexte enthalten nur Servermeldungen |
| Keine Zugangsdaten in Backups | Export und Sicherungen entfernen Benutzername, Personen-IDs, Verbindungsstatus und den Keychain-Schlüssel; das Passwort war nie Teil der Daten |
| HTTPS | Serveradressen werden auf `https` normalisiert; HTTP wird abgelehnt |
| Sitzungen | flüchtige URLSession, manuelles Cookie, `logout` nach jeder Synchronisation, einmalige Re-Authentifizierung |
| Trennen | löscht den Keychain-Eintrag; lokale Daten bleiben erhalten |
| Fehlermeldungen | verständliche deutsche Texte mit Lösungshinweis, keine Rohdaten |

Der Schlüsselbund ist an den Mac gebunden (`ThisDeviceOnly`) und wird nicht mit
Sicherungen synchronisiert. Ein wiederhergestelltes Backup enthält bewusst keine
Verbindungsdaten; nach dem Wiederherstellen ist eine erneute Anmeldung nötig.

---

## 7. Oberfläche

- **Einstellungen → Integrationen** (neu): Verbindung, Schulsuche, Test,
  Automatik, Status, Verlauf, Datenverwaltung.
- **Dashboard-Widget „WebUntis & Vertretungen“**: nächste Stunde, heutige
  Ausfälle/Raumänderungen/Vertretungen, letzte und nächste Synchronisation,
  manueller Abgleich, Sprung zur Übersicht.
- **Vertretungen** (neuer Bereich unter „Übersicht“): Tagesgruppen, Filter nach
  Zeitraum und Art, „Neu“-Markierung, alte/neue Werte, Erkennungszeitpunkt,
  Offline-Hinweis.
- **Stundenplan**: importierte Stunden tragen ein WebUntis-Symbol; im Tagesmodus
  ein Badge. Bearbeiten löst die Stunde bewusst vom Abgleich.
- **Kalender**: externe Stunden sind mit „WebUntis“ beschriftet und haben ein
  eigenes Symbol.
- Die Seitenleiste zeigt neue Vertretungen als Badge.

Alle Flächen verwenden das bestehende Designsystem (`SWPage`, `SWCard`,
`SWBadge`, `SWSpacing`, `SWFont`, `SettingsExplanation`); es gibt keine zweite
Oberflächensprache.

---

## 8. Fehlerbehandlung

| Situation | Verhalten |
|---|---|
| Falsche Zugangsdaten | „Anmeldung fehlgeschlagen …“; keine Datenänderung |
| Server nicht erreichbar | Netzwerkfehler; lokale Daten bleiben, Status „Fehler“ |
| Keine Internetverbindung | Offline-Hinweis; bereits importierte Stunden und Vertretungen bleiben lesbar |
| Abgelaufene Sitzung | automatische Neuanmeldung, ein Wiederholungsversuch |
| Fehlende Berechtigung | Stundenplan läuft weiter; Vertretungen aus Stundenplan-Feldern, Hinweis in der Oberfläche |
| Leerer Stundenplan | Sync gilt als erfolgreich (0 Stunden), keine Fehlmeldung, lokale Daten bleiben |
| Fehlerhafte Antwort | „Antwort konnte nicht gelesen werden“; keine Teilimporte |
| Rate Limit (HTTP 429) | Hinweis, kein automatischer Retry; Intervall erhöhen |
| Konto ohne Klasse/Person | klare Meldung, keine erfundenen Daten |

Ein fehlgeschlagener Lauf schreibt weder Stunden noch Vertretungen um; nur der
Fehlerstatus und der Verlauf werden aktualisiert.

---

## 9. Tests

`SchulwerkTests/WebUntisTests.swift` (21 Tests) deckt ab:

- Server-Normalisierung und HTTPS-Erzwingung,
- JSON-RPC-Transport, Cookie, Re-Authentifizierung nach `-8509`,
- Fehlerabbildung ungültiger Zugangsdaten,
- Stundenplan-Mapping inkl. Raum, Lehrkraft, Klasse, Gruppe, Kürzel,
- Ausfall-/Vertretungs-/Block-Codes,
- Duplikaterkennung über mehrere Synchronisationen,
- Schutz manueller Stunden,
- Vertretungsarten (Ausfall, Raumwechsel, Verschiebung), stabile IDs und
  `firstSeenAt`,
- Filterung schulweiter Meldungen auf die eigene Klasse,
- Entfernen zurückgezogener Meldungen,
- Fallback bei fehlender Vertretungsberechtigung,
- Offline-/Fehlerfall ohne Datenverlust,
- Kalender-Kennzeichnung als extern,
- Persistenz-Roundtrip inkl. Abwärtskompatibilität alter JSON-Dateien,
- Passwort ausschließlich im (In-Memory-)Schlüsselbund, nicht in JSON oder Backup,
- Trennen und Entfernen synchronisierter Daten.

Es werden ausschließlich Mock-Antworten verwendet; die Tests benötigen keine
echten Zugangsdaten und keinen Netzwerkzugriff. Ein echter Verbindungstest ist
erst mit den Zugangsdaten der Schule möglich und kann in der App über
„Verbindung testen“ ausgeführt werden.

Gesamtsuite: **67 Tests, 0 Fehler**.

---

## 10. Einrichtung

1. SCHULWERK öffnen → Einstellungen → **Integrationen**.
2. Optional: Schulnamen suchen und einen Treffer übernehmen.
3. Schule (Loginname), Server, Benutzername und Passwort eintragen.
4. **Verbindung testen** – prüft Anmeldung und Stundenplanabruf.
5. **Verbinden** – speichert das Passwort im Schlüsselbund und startet die erste
   Synchronisation.
6. Intervall festlegen; „Beim App-Start synchronisieren“ ist standardmäßig aktiv.
7. Dashboard-Widget und Bereich **Vertretungen** prüfen.

Zugangsdaten werden von der Schule vergeben (WebUntis-Login, Schul-URL). Bei
Unklarheiten hilft das Sekretariat oder die IT der Schule.

---

## 11. Grenzen

- **Nur Lesen.** SCHULWERK schreibt nichts nach WebUntis.
- **Keine mobilen Sonderfunktionen.** Die nicht dokumentierte Mobile-API wird
  nicht verwendet.
- **Keine Plattform-API.** Ohne genehmigte Plattform-App kein Zugriff auf
  `api.webuntis.com`.
- **Vertretungsplan kann gesperrt sein.** Dann nur Ausfälle/Vertretungstexte aus
  dem Stundenplan; Raumänderungen sind dort nicht immer enthalten.
- **Kein Hintergrundbetrieb bei geschlossener App.** Automatik läuft nur, solange
  SCHULWERK geöffnet ist.
- **Keine Noten-/Hausaufgaben-/Abwesenheitssynchronisation.** Diese Bereiche
  bleiben lokal; die JSON-RPC-Schnittstelle bietet dafür keine verlässlichen
  Schüler-Endpunkte.
- **Keine Ferien-Synchronisation.** Ferien bleiben lokal gepflegt; WebUntis-
  Stunden an einem lokal eingetragenen Ferientag werden als datierte Einträge
  dennoch angezeigt.
- **Schulsuche ist ein Komfortdienst.** Bei Ausfall manuell eintragen.

---

## 12. Dateien

| Datei | Verantwortung |
|---|---|
| `Integrations/WebUntis/WebUntisAPI.swift` | Protokoll, DTOs, flexible Datums-/Zeitwerte, Fehler, stabile IDs |
| `Integrations/WebUntis/WebUntisClient.swift` | JSON-RPC-Transport, Authentifizierung, Sitzung, Schulsuche |
| `Integrations/WebUntis/WebUntisMapper.swift` | reine Abbildung von Stunden und Vertretungen, Duplikaterkennung |
| `Integrations/WebUntis/WebUntisSyncEngine.swift` | Abruf, Zusammenführung, Konfliktregeln, Verlauf |
| `Integrations/WebUntis/WebUntisCoordinator.swift` | Verbindung, Keychain, Automatik, Status |
| `Integrations/WebUntis/WebUntisSecrets.swift` | Keychain- und In-Memory-Speicher |
| `Integrations/WebUntis/WebUntisModels.swift` | Zustand, Vertretungsmodell, Server-Normalisierung |
| `Features/System/SettingsWebUntis.swift` | Einstellungen → Integrationen |
| `Features/Overview/SubstitutionsView.swift` | Vertretungsübersicht |
| `Features/Overview/DashboardWebUntisWidget.swift` | Dashboard-Widget |
| `SchulwerkTests/WebUntisTests.swift` | 21 Tests mit Mocks |
