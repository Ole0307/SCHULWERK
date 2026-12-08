# WebUntis-Integration

SCHULWERK verbindet sich direkt mit dem WebUntis-Konto der Schule, synchronisiert
Stundenplan, Vertretungen, Prüfungen und optional Abwesenheiten und führt sie mit
den lokalen Daten zusammen.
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
| Prüfungen | `getExamTypes` + `getExams`, inkl. Datum, Zeit, Fach, Klasse, Raum (soweit geliefert) |
| Abwesenheiten | optionaler, rein lesender `getTimetableWithAbsences`-Abruf mit Entschuldigungsstatus |
| Tagesplan | Ausfälle, Raum- und Lehrkraftwechsel werden auf den tatsächlichen Tag angewendet |
| Automatik | beim Start, regelmäßig im Hintergrund (solange die App läuft), jederzeit manuell |
| Dashboard | eigenes Widget mit nächster Stunde, heutigen Änderungen und Synchronisationsstatus |
| Menüleiste | laufende Stunde, Pause, Feierabend, nächster Schultag, Änderungen und Schnellnotiz |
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
| `getTimetableWithAbsences` | Abwesenheiten des angemeldeten Kontos | `options.startDate`, `options.endDate` |
| `getExamTypes` | Prüfungsarten | `{}` |
| `getExams` | Prüfungen je Prüfungsart | `examTypeId`, `startDate`, `endDate` |
| `getSubjects` / `getKlassen` | Namen für Prüfungen auflösen | `{}` |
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
- `-8509` hat **zwei Bedeutungen**: abgelaufene Sitzung **oder** fehlendes Recht
  (`no right for getSubstitutions()`). Es entscheidet zuerst der Meldungstext;
  nur wenn er nicht auf ein Recht hinweist, gilt die Sitzung als abgelaufen.
- `-8520` mit `not authenticated` ist die unbekannte bzw. abgelaufene Sitzung
  dieses Servers. `-8504` und `-8520` mit Rechtetext bedeuten fehlende
  Berechtigung.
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
5. Läuft eine Sitzung während eines Abrufs ab (`not authenticated`, `-8520`
   oder eine Meldung mit „session“), wird genau einmal neu angemeldet und der
   Aufruf wiederholt. Mehrere parallele Anfragen teilen sich dabei **eine**
   Neuanmeldung (Single-Flight), statt mehrfach gleichzeitig `authenticate`
   aufzurufen. Ein `-8509` mit „no right …“ löst **keine** Neuanmeldung aus.
6. Meldet WebUntis auch nach dieser Neuanmeldung noch eine abgelaufene Sitzung,
   wiederholt die App die **gesamte Synchronisation** einmal mit einem frischen
   Client und einer neuen Sitzung. Erst wenn auch das scheitert, gilt der Lauf
   als fehlgeschlagen.
7. RPC-Fehler werden in dieser Reihenfolge getrennt: Rechtetext („no right“,
   „permission“, „berechtig“) → fehlende Bereichsberechtigung; Passworttext →
   Anmeldefehler; `-8509`/`-8520`/„session“/„not authenticated“ → abgelaufene
   Sitzung; HTTP 401/403 → abgelehnte Anmeldung. Eine fehlende
   Bereichsberechtigung wird **nie** als abgelaufene Sitzung gemeldet – auch
   dann nicht, wenn der Server dafür den Code `-8509` verwendet.
8. Bei jeder Synchronisation werden nur die aktivierten Bereiche abgefragt.
   Standard sind Anmeldung, Stundenplan, Vertretungen und Prüfungen; die
   Prüfungsabfrage benötigt zusätzlich `getExamTypes` und je Prüfungsart ein
   `getExams`. Abwesenheiten sind standardmäßig deaktiviert.

### 3.1 Statusbegriffe

Die Oberfläche unterscheidet bewusst fünf Dinge:

| Anzeige | Bedeutung |
|---|---|
| Zugangsdaten hinterlegt | Server, Schule und Benutzer sind gesetzt (`credentialKey`) |
| Anmeldung erfolgreich | `authenticate` wurde vom Server akzeptiert (`authenticatedAt`) |
| Sitzung | wird bei jedem Lauf neu aufgebaut; „nicht aktiv“ heißt: letzter Lauf ohne gültige Sitzung |
| Letzte Synchronisation | erfolgreich (`lastSuccessfulSyncAt`) oder fehlgeschlagen (`lastErrorAt`) |
| Berechtigungen | nur echte Rechtehinweise der Bereiche (`permissionNotes`), getrennt von Warnungen (`syncWarnings`) |

„Verbunden“ erscheint nur, wenn der letzte Lauf tatsächlich erfolgreich war.
Ein Fehler oder eine abgelaufene Sitzung hat immer Vorrang und zeigt „Fehler“;
die Verbindungsdetails bleiben dabei sichtbar, weil die Zugangsdaten weiterhin
hinterlegt sind.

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

### 4.5 Prüfungen

Die offizielle JSON-RPC-Spezifikation verlangt für `getExams` eine
`examTypeId`. SCHULWERK liest deshalb zuerst `getExamTypes` und ruft
`getExams` für jede Prüfungsart ab. Liefert ein Server keine Typen, wird
zusätzlich `examTypeId = 0` versucht. Ergebnisse werden über die WebUntis-ID
dedupliziert.
Das Prüfungsfenster reicht von 45 Tagen vor bis 180 Tage nach dem aktuellen
Montag.

Übernommen werden:

- Datum und Uhrzeit (`startTime`/`endTime`), sofern geliefert,
- Fach und Klasse (aufgelöst über die Antwort oder `getSubjects`/`getKlassen`),
- Raum, sofern das Exam-Objekt ein Raumfeld enthält,
- Prüfungsart (Klassenarbeit, Prüfung, Präsentation, Projekt) und
- ein stabiler `externalID` sowie `lastSyncedAt`.

Fehlt eine Fachbezeichnung, wird die Prüfung **nicht** mit einem erfundenen
Namen importiert. Manuelle Prüfungen bleiben unangetastet; existiert bereits
eine manuelle Prüfung am selben Tag im selben Fach, wird der Import als Duplikat
übersprungen. Bei einem erfolgreichen Abruf werden nur importierte Prüfungen im
Zeitfenster ersetzt; verschwindet eine Prüfung aus WebUntis, wird sie entfernt.

**Berechtigungen:** `getExamTypes` benötigt „Prüfungsarten lesen“, `getExams`
„Prüfungen lesen“. Viele Schülerkonten haben diese Rechte nicht. Dann bleibt der
lokale Prüfungsbestand unverändert und die Einstellungen zeigen eine Warnung.
Wird eine importierte Prüfung in SCHULWERK bearbeitet, wird sie bewusst zu einem
lokalen Eintrag (`origin = .manual`, `externalID = nil`) und nicht mehr
überschrieben.

### 4.6 Abwesenheiten

`getTimetableWithAbsences` ist die dokumentierte JSON-RPC-Methode für
Abwesenheitsdaten. Sie wird nur abgefragt, wenn „Abwesenheiten synchronisieren“
in den Einstellungen aktiviert ist (Standard: aus). Übernommen werden Datum,
Zeitraum, Fach (soweit auflösbar), Abwesenheitsgrund, `absentTime` und der
Entschuldigungsstatus.
Das Fenster umfasst 60 Tage zurück und 30 Tage voraus.

Der Status wird transparent abgebildet: `excuseStatus = 1` bzw. „entschuldigt“
ergibt **Entschuldigt**, `0`/offen **Unentschuldigt**; der Rohwert bleibt im
Notiztext erhalten. Die Einträge erscheinen in der bestehenden
Anwesenheitsstatistik und tragen `origin = .webUntis`. Manuelle Anwesenheits-
einträge am selben Tag/Fach verhindern einen Import. Es wird ausschließlich
gelesen; SCHULWERK ändert keine Entschuldigung in WebUntis.

**Berechtigung:** „Schülerabwesenheiten“. Ohne dieses Recht wird der Bereich
übersprungen, die übrige Synchronisation läuft weiter.
Bearbeitete importierte Einträge werden wie Prüfungen zu lokalen Einträgen und
bleiben bei der nächsten Synchronisation erhalten.

### 4.7 Tatsächlicher Tagesplan

Regulärer Stundenplan und tatsächlicher Tag werden getrennt behandelt:

- Der importierte Datensatz bleibt als terminierte Stunde erhalten.
- Liegt für denselben Zeitraum ein Ausfall vor, wird die Stunde in der
  Tagesansicht als **Ausfall** geführt und von „nächste Stunde“ und der
  Menüleiste ausgeschlossen.
- Raumwechsel aktualisieren den angezeigten Raum, Lehrkraftwechsel und
  Verschiebungen werden als Änderung ausgewiesen.
- Manuelle Stunden werden dabei nie verändert.
- Eine Verschiebung auf einen anderen Tag macht den alten Termin zum Ausfall.
  Der neue Termin wird nur angezeigt, wenn WebUntis ihn im Stundenplan selbst
  ausweist; SCHULWERK erfindet keinen Ersatztermin.

WebUntis liefert Datum und Uhrzeit als Schulzeit ohne Zeitzonenangabe. SCHULWERK
interpretiert beides in der lokalen Zeitzone des Macs und rechnet nicht über UTC
um; dadurch bleiben Sommer- und Winterzeit sowie Stunden über Mitternacht
konsistent. Datumsvergleiche laufen über den gregorianischen Kalender.

Die Menüleiste verwendet den aktuellen Zeitpunkt, nicht nur das Kalenderdatum:
laufende Stunde, Pause bis zur nächsten Stunde, Unterrichtsbeginn, Feierabend,
„heute kein Unterricht“ und „kein Schultag“ sind getrennte Zustände.

### 4.8 Automatik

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
`Exam` und `AttendanceRecord` wurden abwärtskompatibel erweitert um
`origin`, `externalID`, `lastSyncedAt`, Zeitangaben und (bei Prüfungen) Raum
und Klasse. `Note` hat ein optionales Bezugsdatum für Schnellnotizen.
`SchoolData.webUntis` (optional, abwärtskompatibel) hält:

- Zugang ohne Passwort (Server, Schule, Benutzername, Personen-/Klassen-IDs),
- Synchronisationsoptionen und -status,
- letzte und nächste Synchronisation, Fehler, Verlauf,
- Vertretungsliste mit Herkunft und Erkennungszeitpunkt,
- Schalter für Stundenplan, Vertretungen, Prüfungen und Abwesenheiten,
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
  Bereiche (Stundenplan, Vertretungen, Prüfungen, Abwesenheiten), Automatik,
  Status, Verlauf, Datenverwaltung.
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
- **Menüleiste**: laufende Stunde mit Restzeit, Pause bis zur nächsten Stunde,
  Feierabend, nächster Schultag, hervorgehobene Ausfälle/Raumwechsel,
  Schnellzugriff auf Aufgaben/Prüfungen, Schnellnotiz (⌘⇧N) und Öffnen der App.
  Die Anzeige aktualisiert sich alle 30 Sekunden.
  Das Popup verwendet bewusst **keine** `ScrollView`: Ein `MenuBarExtra` im
  `.window`-Stil misst seine Höhe am idealen Inhalt, eine ScrollView hat keine
  eigene ideale Höhe und kollabierte dadurch auf 0 (sichtbar war nur der leere
  Rahmen). Der Inhalt ist begrenzt (drei Änderungen, zwei Aufgaben) und wächst
  mit Schnellnotiz und Vertretungen dynamisch mit.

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
| Abgelaufene Sitzung | automatische Neuanmeldung je Anfrage, danach Wiederholung des gesamten Laufs; Status „Fehler“, nicht „Verbunden“ |
| Fehlende Berechtigung | nur der betroffene Bereich wird übersprungen; Status bleibt erfolgreich, oranger Rechtehinweis mit Servermeldung (z. B. „no right for getSubstitutions()“) |
| `-8509` mit „no right …“ | fehlende Bereichsberechtigung, **kein** Sitzungsfehler, keine Neuanmeldung |
| Fehler in einem optionalen Bereich | andere Bereiche laufen weiter; Warnung in `syncWarnings`, lokale Daten des Bereichs bleiben |
| Netzwerkfehler | gesamter Lauf scheitert (alle Bereiche betroffen), lokale Daten bleiben |
| Leerer Stundenplan | Sync gilt als erfolgreich (0 Stunden), keine Fehlmeldung, lokale Daten bleiben |
| Fehlerhafte Antwort | „Antwort konnte nicht gelesen werden“; keine Teilimporte |
| Rate Limit (HTTP 429) | Hinweis, kein automatischer Retry; Intervall erhöhen |
| Konto ohne Klasse/Person | klare Meldung, keine erfundenen Daten |

Ein fehlgeschlagener Lauf schreibt weder Stunden noch Vertretungen um; nur der
Fehlerstatus und der Verlauf werden aktualisiert.

---

## 9. Tests

`SchulwerkTests/WebUntisTests.swift` (40 Tests) deckt ab:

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
- Trennen und Entfernen synchronisierter Daten,
- Prüfungsimport, Prüfungslöschung und Schutz manueller Prüfungen,
- optionaler Abwesenheitsimport inkl. Entschuldigungsstatus und Duplikatschutz,
- Anwendung von Ausfällen und Raumwechseln auf den Tagesplan,
- Menüleisten-Zustände für laufende Stunde, Pause, Schulbeginn, Feierabend,
  schulfreie Tage und Ausfälle an Zeitgrenzen,
- Erneuerung einer abgelaufenen Sitzung mit Wiederholung des gesamten Laufs,
- dauerhaft abgelaufene Sitzung: Status „Fehler“, `isConnected == false`,
  keine Verwechslung mit einer Bereichsberechtigung, Daten bleiben erhalten,
- fehlende Vertretungsberechtigung erzeugt keinen Sitzungsfehler,
- Fehler bei Prüfungen blockiert den Stundenplan nicht,
- Statusanzeige bevorzugt „Fehler“ vor „Verbunden“,
- Schnellnotiz-Speicherung aus der Menüleiste,
- echte Serverantwort `-8509` + `no right for …` wird als Berechtigung und
  **nicht** als Sitzung gewertet (keine Neuanmeldung, kein flacher Zweitversuch),
- `-8520` + `not authenticated` löst genau eine Neuanmeldung aus,
- Schülerkonto ohne Vertretungs-, Prüfungs- und Abwesenheitsrecht: Lauf bleibt
  erfolgreich, Stundenplan wird importiert, drei getrennte Rechtehinweise,
- Diagnoseprotokoll enthält weder Passwort noch vollständige Sitzungs-ID.

`SchulwerkTests/MenuBarPopupTests.swift` (1 Test) prüft, dass der Popup-Inhalt
eine eigene ideale Höhe hat (Regression gegen das leere Menüleisten-Popup).

Es werden ausschließlich Mock-Antworten verwendet; die Tests benötigen keine
echten Zugangsdaten und keinen Netzwerkzugriff. Ein echter Verbindungstest ist
nur mit den Zugangsdaten der Schule möglich und kann in der App über
„Verbindung testen“ ausgeführt werden.

### 9.1 Echte Prüfung gegen den Schulserver

Der Client wurde mit den echten Zugangsdaten eines **Schülerkontos**
(`personType 5`) gegen den Schulserver geprüft. Reproduzierbar mit
`Scripts/webuntis-probe.py --keychain` (Passwort aus dem SCHULWERK-Schlüsselbund,
Ausgabe ohne Passwort und ohne Sitzungs-ID).

| Methode | HTTP | JSON-RPC | Ergebnis | Datensätze |
|---|---|---|---|---|
| `authenticate` | 200 | `result` | Anmeldung akzeptiert, `klasseId` vorhanden | – |
| `getLatestImportTime` | 200 | `result` | Sitzung gültig | – |
| `getTimetable` | 200 | `result` | **erlaubt** | 114 |
| `getSubstitutions` | 200 | `-8509` | `no right for getSubstitutions()` | 0 |
| `getExamTypes` | 200 | `-8509` | `no right for getExamTypes()` | 0 |
| `getExams` | 200 | `-8509` | `no right for getExams()` | 0 |
| `getTimetableWithAbsences` | 200 | `-8509` | `no right for getTimetableWithAbsences()` | 0 |
| `getSubjects` | 200 | `result` | **erlaubt** | 475 |
| `getKlassen` | 200 | `result` | **erlaubt** | 114 |
| `logout` | 200 | `result` | Sitzung beendet | – |

Beobachtungen aus demselben Lauf:

- Eine Anmeldung, danach dieselbe Sitzung (32 Zeichen) für **alle** Aufrufe bis
  zum `logout`; kein Logout zwischen Anmeldung und Datenabruf.
- Der Stundenplan wird mit `options` und dem Klassen-Element (Typ 1) geliefert;
  ein flacher Zweitversuch wird vom Server mit `-32601 Method not found`
  beantwortet und ist deshalb entfernt.
- Die vier gesperrten Methoden antworten mit HTTP 200 und `-8509`, obwohl die
  Sitzung nachweislich gültig bleibt (danach liefert `getSubjects` weiter Daten).
  Das ist eine **Berechtigungsfrage der Schülerrolle**, kein Sitzungsproblem.
- Konsequenz: Der Lauf importiert den Stundenplan und leitet Ausfälle aus ihm ab;
  Vertretungsplan, Prüfungen und Abwesenheiten erscheinen als orange
  Rechtehinweise. „Verbunden“ bleibt grün, weil die Synchronisation gelingt.

### 9.2 Diagnoseprotokoll

Jeder Lauf schreibt ein redigiertes Protokoll nach
`~/Library/Application Support/SCHULWERK/webuntis-diagnose.log` (max. 512 KB,
wird ersetzt): Anmeldung, jeder JSON-RPC-Aufruf mit HTTP-Status, Fehlercode und
Datensatzanzahl, Abmeldung. Passwörter werden nie geschrieben, Sitzungs-IDs nur
als Länge. Abschalten mit `SCHULWERK_WEBUNTIS_LOG=0`.

Gesamtsuite: **110 Tests, 0 Fehler** (40 davon WebUntis).

---

## 10. Einrichtung

1. SCHULWERK öffnen → Einstellungen → **Integrationen**.
2. Optional: Schulnamen suchen und einen Treffer übernehmen.
3. Schule (Loginname), Server, Benutzername und Passwort eintragen.
4. **Verbindung testen** – prüft Anmeldung und Stundenplanabruf.
5. **Verbinden** – speichert das Passwort im Schlüsselbund und startet die erste
   Synchronisation.
6. Intervall festlegen; „Beim App-Start synchronisieren“ ist standardmäßig aktiv.
7. Optional Prüfungen und Abwesenheiten aktivieren; beide sind
   berechtigungsabhängig.
8. Dashboard-Widget, Bereich **Vertretungen** und Menüleiste prüfen.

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
- **Schülerkonten sind häufig eingeschränkt.** Beim geprüften Konto sind
  `getSubstitutions`, `getExamTypes`, `getExams` und `getTimetableWithAbsences`
  gesperrt; `getTimetable`, `getSubjects` und `getKlassen` funktionieren. Die App
  weist das getrennt aus, statt die Sitzung als abgelaufen zu melden.
- **Prüfungen und Abwesenheiten sind berechtigungsabhängig.** Fehlt das Recht,
  bleiben die lokalen Daten unverändert; es werden keine Daten simuliert.
- **Prüfungsräume sind nicht in jeder Serverversion enthalten.** Das offizielle
  Exam-Objekt der JSON-RPC-Spezifikation führt keine Räume; vorhandene
  Raumfelder werden übernommen, sonst bleibt der Raum leer.
- **Kein Hintergrundbetrieb bei geschlossener App.** Automatik läuft nur, solange
  SCHULWERK geöffnet ist.
- **Keine Noten-/Hausaufgabensynchronisation.** Diese Bereiche bleiben lokal; die
  JSON-RPC-Schnittstelle bietet dafür keine verlässlichen Schüler-Endpunkte.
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
| `App/MenuBarTimeline.swift` | testbare Zeitlogik des Menüleisten-Assistenten |
| `Integrations/WebUntis/WebUntisDiagnostics.swift` | redigiertes Ablaufprotokoll (keine Passwörter/Sitzungs-IDs) |
| `SchulwerkTests/WebUntisTests.swift` | 40 Tests mit Mocks und echten Serverantworten |
| `Scripts/webuntis-probe.py` | echter Verbindungstest je Methode |
