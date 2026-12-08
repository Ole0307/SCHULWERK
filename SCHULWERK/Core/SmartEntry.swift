import Foundation

// MARK: - Kategorien

/// Die Absicht einer natürlichsprachlichen Eingabe. Jede Kategorie wird auf
/// ein bestehendes Modell abgebildet – es gibt keine parallelen Datentöpfe.
enum SmartEntryKind: String, CaseIterable, Identifiable, Codable, Hashable {
    case exam
    case homework
    case task
    case reminder
    case studyTask
    case note
    case transcript
    case lessonContent
    case examPreparation
    case generalNote

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exam: return "Prüfung"
        case .homework: return "Hausaufgabe"
        case .task: return "Aufgabe"
        case .reminder: return "Erinnerung"
        case .studyTask: return "Lernaufgabe"
        case .note: return "Notiz"
        case .transcript: return "Mitschrift"
        case .lessonContent: return "Unterrichtsinhalt"
        case .examPreparation: return "Prüfungsvorbereitung"
        case .generalNote: return "Allgemeine Notiz"
        }
    }

    var symbol: String {
        switch self {
        case .exam: return "doc.text.fill"
        case .homework: return "pencil.and.list.clipboard"
        case .task: return "checklist"
        case .reminder: return "bell.fill"
        case .studyTask: return "book.closed.fill"
        case .note: return "note.text"
        case .transcript: return "pencil.line"
        case .lessonContent: return "book.pages.fill"
        case .examPreparation: return "doc.text.magnifyingglass"
        case .generalNote: return "text.alignleft"
        }
    }

    var noteCategory: NoteCategory? {
        switch self {
        case .note: return .note
        case .transcript: return .transcript
        case .lessonContent: return .content
        case .examPreparation: return .examPreparation
        case .generalNote: return .note
        default: return nil
        }
    }

    var isNoteLike: Bool { noteCategory != nil }
}

/// Unterrichtskontext für Menüleiste und HUD – absichtlich unabhängig von der
/// View-Schicht, damit die Erkennung testbar bleibt.
struct SmartEntryContext: Equatable {
    var lessonID: UUID?
    var subjectID: UUID
    var subjectName: String
    var room: String = ""
    var timeRange: String = ""
    var date: Date

    var label: String {
        var parts: [String] = [subjectName]
        if !room.isEmpty { parts.append("Raum \(room)") }
        if !timeRange.isEmpty { parts.append(timeRange) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Entwurf

struct SmartEntryDraft: Equatable {
    var kind: SmartEntryKind = .task
    var title = ""
    var details = ""
    var subjectID: UUID?
    var subjectName = ""
    var explicitSubject = false
    var date: Date?
    var hasTime = false
    var priority: TaskPriority = .medium
    var examKind: ExamKind = .exam
    var noteCategory: NoteCategory = .note
    var alternatives: [SmartEntryKind] = []
    var usedLessonContext = false
    var lessonID: UUID?
    var lessonContextText = ""
    var rawInput = ""
    /// Kurze Begründung der Erkennung, z. B. „Schlüsselwort ‚Hausaufgabe‘“.
    var reason = ""

    var isAmbiguous: Bool { !alternatives.isEmpty }

    var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var validationMessage: String? {
        if trimmedTitle.isEmpty { return "Titel fehlt." }
        if kind == .exam, subjectID == nil { return "Für eine Prüfung wird ein Fach benötigt." }
        if kind == .exam, date == nil { return "Für eine Prüfung wird ein Datum benötigt." }
        return nil
    }

    var canSave: Bool { validationMessage == nil }
}

// MARK: - Parser

enum SmartEntryParser {
    // MARK: Öffentlich

    static func parse(
        _ input: String,
        subjects: [Subject],
        context: SmartEntryContext? = nil,
        now: Date = Date()
    ) -> SmartEntryDraft {
        var draft = SmartEntryDraft()
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.rawInput = raw
        guard !raw.isEmpty else { return draft }

        let dateResult = parseDate(in: raw, now: now)
        draft.date = dateResult.date
        draft.hasTime = dateResult.hasTime

        var working = raw
        for removal in dateResult.removals {
            working = working.replacingOccurrences(of: removal, with: " ", options: .caseInsensitive)
        }

        let subjectResult = resolveSubject(in: working, subjects: subjects)
        working = subjectResult.remaining
        if let subject = subjectResult.subject {
            draft.subjectID = subject.id
            draft.subjectName = subject.name
            draft.explicitSubject = true
        } else if let context {
            draft.subjectID = context.subjectID
            draft.subjectName = context.subjectName
            draft.usedLessonContext = true
            draft.lessonID = context.lessonID
            draft.lessonContextText = context.label
        }

        let classification = classify(raw)
        draft.kind = classification.kind
        draft.alternatives = classification.alternatives
        draft.reason = classification.reason
        draft.noteCategory = classification.kind.noteCategory ?? .note
        draft.examKind = classification.examKind

        if contains(#"\b(wichtig|dringend|asap|sofort|heute noch|!!)\b"#, in: raw) {
            draft.priority = .high
        } else if contains(#"\b(irgendwann|später|spaeter|unwichtig)\b"#, in: raw) {
            draft.priority = .low
        }

        draft.title = cleanedTitle(
            working,
            original: raw,
            kind: draft.kind,
            subjectName: draft.subjectName
        )
        draft.details = raw
        return draft
    }

    static func parse(
        _ input: String,
        store: SchoolStore,
        context: SmartEntryContext? = nil,
        now: Date = Date()
    ) -> SmartEntryDraft {
        parse(input, subjects: store.sortedSubjects, context: context, now: now)
    }

    // MARK: Klassifizierung

    struct Classification {
        var kind: SmartEntryKind
        var alternatives: [SmartEntryKind]
        var examKind: ExamKind
        var reason: String
    }

    static func classify(_ text: String) -> Classification {
        let scores = SmartEntryKind.allCases.map { kind in
            (kind, score(kind, in: text))
        }
        let sorted = scores.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return order(lhs.0) < order(rhs.0)
        }
        let best = sorted[0]
        guard best.1 > 0 else {
            return Classification(
                kind: .task,
                alternatives: [.note, .reminder],
                examKind: .exam,
                reason: "Keine eindeutigen Schlüsselwörter – bitte Typ bestätigen."
            )
        }
        let alternatives = sorted
            .dropFirst()
            .filter { $0.1 > 0 && best.1 - $0.1 <= 1 }
            .map(\.0)
        return Classification(
            kind: best.0,
            alternatives: alternatives,
            examKind: examKind(in: text),
            reason: reason(for: best.0)
        )
    }

    private static func order(_ kind: SmartEntryKind) -> Int {
        switch kind {
        case .examPreparation: return 0
        case .exam: return 1
        case .homework: return 2
        case .lessonContent: return 3
        case .transcript: return 4
        case .studyTask: return 5
        case .reminder: return 6
        case .note, .generalNote: return 7
        case .task: return 8
        }
    }

    private static func score(_ kind: SmartEntryKind, in text: String) -> Int {
        let patterns: [(String, Int)]
        switch kind {
        case .exam:
            patterns = [
                (#"\bprüfung(en)?\b"#, 5),
                (#"\bpruefung(en)?\b"#, 5),
                (#"\bklausur(en)?\b"#, 5),
                (#"\bklassenarbeit(en)?\b"#, 5),
                (#"\bschulaufgaben?\b"#, 4),
                (#"\btests?\b"#, 3),
                (#"\bex\b"#, 2),
                (#"\b(arbeit|klausur)\s+schreiben\b"#, 2),
                (#"\bmündliche\s+prüfung\b"#, 2)
            ]
        case .homework:
            patterns = [
                (#"\bhausaufgaben?\b"#, 6),
                (#"\bhausi\b"#, 6),
                (#"\bhü\b"#, 5),
                (#"\bhue\b"#, 5),
                (#"\baufgaben?\s+(bis|zum|für|fuer)\b"#, 2),
                (#"\bseite\s+\d+"#, 2),
                (#"\barbeitsblatt\b"#, 3),
                (#"\bübungsblatt\b|\buebungsblatt\b"#, 3),
                (#"\bbuch\b.*\bseite\b"#, 2)
            ]
        case .task:
            patterns = [
                (#"\baufgaben?\b"#, 3),
                (#"\bto-?do\b"#, 5),
                (#"\berledigen\b"#, 2),
                (#"\bfertig\s+machen\b"#, 4),
                (#"\bmuss\b"#, 1),
                (#"\bvorbereiten\b"#, 2),
                (#"\bbesorgen\b|\bkaufen\b|\bmitnehmen\b"#, 3)
            ]
        case .reminder:
            patterns = [
                (#"\berinner(ung|ungen|n)?\b"#, 5),
                (#"\bdenk\s+daran\b"#, 6),
                (#"\bnicht\s+vergessen\b"#, 6),
                (#"\bnachfragen\b"#, 4),
                (#"\bfragen\b"#, 3),
                (#"\babgeben\b"#, 2),
                (#"\bmitbringen\b"#, 2),
                (#"\btermin\b"#, 4)
            ]
        case .studyTask:
            patterns = [
                (#"\blernzettel\b"#, 6),
                (#"\blernaufgaben?\b"#, 6),
                (#"\blernen\b"#, 3),
                (#"\bwiederholen\b"#, 4),
                (#"\büben\b|\bueben\b"#, 3),
                (#"\bzusammenfassung\b"#, 4),
                (#"\bkarteikarten\b"#, 4),
                (#"\bübungsaufgaben\b"#, 3),
                (#"\bvorbereiten\b"#, 1)
            ]
        case .transcript:
            patterns = [
                (#"\bmitschrift\b"#, 6),
                (#"\bmitgeschrieben\b"#, 6),
                (#"\bprotokoll\b"#, 4),
                (#"\bnotiert\b"#, 3)
            ]
        case .lessonContent:
            patterns = [
                (#"\bbehandelt\b"#, 5),
                (#"\bdurchgenommen\b"#, 5),
                (#"\bthema\s+(war|ist|heute)\b"#, 4),
                (#"\bunterrichtsinhalt\b"#, 6),
                (#"\bgelernt\b"#, 2),
                (#"\bim\s+unterricht\b"#, 3),
                (#"\bheute\b.*\b(gemacht|gelernt)\b"#, 2)
            ]
        case .examPreparation:
            patterns = [
                (#"\bprüfungsvorbereitung\b"#, 9),
                (#"\bpruefungsvorbereitung\b"#, 9),
                (#"\bklausurvorbereitung\b"#, 9),
                (#"\bprüfungsstoff\b"#, 8),
                (#"\bfür\s+die\s+(prüfung|klausur)\b"#, 5),
                (#"\bprüfung\s+lernen\b"#, 5)
            ]
        case .note, .generalNote:
            patterns = [
                (#"\bnotiz\b"#, 5),
                (#"\bnotiere\b"#, 4),
                (#"\bhinweis\b"#, 3),
                (#"\binfo\b"#, 2),
                (#"\bidee\b"#, 2),
                (#"\bmerkzettel\b"#, 4)
            ]
        }
        return patterns.reduce(0) { total, entry in
            total + (contains(entry.0, in: text) ? entry.1 : 0)
        }
    }

    private static func examKind(in text: String) -> ExamKind {
        if contains(#"\b(referat|präsentation|praesentation)\b"#, in: text) { return .presentation }
        if contains(#"\bprojektarbeit\b"#, in: text) { return .project }
        if contains(#"\b(klausur|prüfung|pruefung)\b"#, in: text) { return .exam }
        return .classTest
    }

    private static func reason(for kind: SmartEntryKind) -> String {
        switch kind {
        case .exam: return "Prüfungsschlüsselwort erkannt"
        case .homework: return "Hausaufgabe erkannt"
        case .task: return "Aufgabenformulierung erkannt"
        case .reminder: return "Erinnerung erkannt"
        case .studyTask: return "Lernformulierung erkannt"
        case .note: return "Notiz erkannt"
        case .transcript: return "Mitschrift erkannt"
        case .lessonContent: return "Unterrichtsinhalt erkannt"
        case .examPreparation: return "Prüfungsvorbereitung erkannt"
        case .generalNote: return "Allgemeine Notiz"
        }
    }

    // MARK: Datum

    struct DateResult {
        var date: Date?
        var hasTime = false
        var removals: [String] = []
    }

    static func parseDate(in text: String, now: Date = Date()) -> DateResult {
        var result = DateResult()
        let today = DateKit.startOfDay(now)

        // 1. 11.02.2027 oder 11.2.
        if let match = match(#"\b(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{2,4})?"#, in: text),
           let day = Int(match.groups[0]), let month = Int(match.groups[1]),
           (1...31).contains(day), (1...12).contains(month) {
            var year = DateKit.calendar.component(.year, from: now)
            if match.groups.count > 2, let rawYear = Int(match.groups[2]), rawYear > 0 {
                year = rawYear < 100 ? 2000 + rawYear : rawYear
            }
            if let date = makeDate(year: year, month: month, day: day) {
                let explicitYear = match.groups.count > 2 && !match.groups[2].isEmpty
                result.date = (!explicitYear && date < today)
                    ? makeDate(year: year + 1, month: month, day: day) ?? date
                    : date
                result.removals.append(match.full)
            }
        }

        // 2. 11. Februar / 11. Feb. 2027
        if result.date == nil,
           let match = match(#"\b(\d{1,2})\.?\s*(januar|jan\.?|februar|feb\.?|märz|maerz|mär\.?|april|apr\.?|mai|juni?|juli?|august|aug\.?|september|sept\.?|oktober|okt\.?|november|nov\.?|dezember|dez\.?)\b\.?\s*(\d{4})?"#, in: text),
           let day = Int(match.groups[0]),
           let month = monthNumber(match.groups[1]) {
            var year = DateKit.calendar.component(.year, from: now)
            if match.groups.count > 2, let rawYear = Int(match.groups[2]), rawYear > 0 {
                year = rawYear
            }
            if let date = makeDate(year: year, month: month, day: day) {
                let explicitYear = match.groups.count > 2 && !match.groups[2].isEmpty
                result.date = (!explicitYear && date < today)
                    ? makeDate(year: year + 1, month: month, day: day) ?? date
                    : date
                result.removals.append(match.full)
            }
        }

        // 3. Relative Tage
        if result.date == nil {
            if let match = match(#"\b(übermorgen|uebermorgen)\b"#, in: text) {
                result.date = DateKit.adding(days: 2, to: today)
                result.removals.append(match.full)
            } else if let match = match(#"\bmorgen\b"#, in: text), !contains(#"heute\s+morgen"#, in: text) {
                result.date = DateKit.adding(days: 1, to: today)
                result.removals.append(match.full)
            } else if let match = match(#"\bheute\b"#, in: text) {
                result.date = today
                result.removals.append(match.full)
            }
        }

        // 4. In drei Tagen / in zwei Wochen
        if result.date == nil,
           let match = match(#"\bin\s+(\d{1,2}|ein(?:er|em|en)?|zwei|drei|vier|fünf|fuenf|sechs|sieben|acht|neun|zehn|vierzehn)\s+(tag(?:en)?|woche(?:n)?|monat(?:en)?)\b"#, in: text),
           let amount = number(match.groups[0]) {
            let unit = match.groups[1].lowercased()
            if unit.hasPrefix("tag") {
                result.date = DateKit.adding(days: amount, to: today)
            } else if unit.hasPrefix("woche") {
                result.date = DateKit.adding(days: amount * 7, to: today)
            } else {
                result.date = DateKit.calendar.date(byAdding: .month, value: amount, to: today)
            }
            result.removals.append(match.full)
        }

        // 5. Ende / Anfang nächster Woche
        if result.date == nil,
           let match = match(#"\b(ende|anfang)\s+(dieser|nächster|naechster)\s+woche\b"#, in: text) {
            let startOfNextWeek = nextMonday(after: today)
            result.date = match.groups[0].lowercased() == "ende"
                ? DateKit.adding(days: 4, to: startOfNextWeek)
                : startOfNextWeek
            result.removals.append(match.full)
        }

        // 6. Wochentag, optional mit „nächsten/diesen“
        if result.date == nil,
           let match = match(#"\b(?:am\s+)?(?:(diesen|diese|kommenden|nächsten|naechsten)\s+)?(montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)\b"#, in: text),
           let weekday = weekdayNumber(match.groups[1]) {
            let modifier = match.groups[0].lowercased()
            result.date = weekdayDate(weekday, modifier: modifier, now: now)
            result.removals.append(match.full)
        }

        // 7. Nächste / diese Woche ohne Wochentag
        if result.date == nil,
           let match = match(#"\b(nächste|naechste|kommende)\s+woche\b"#, in: text) {
            result.date = nextMonday(after: today)
            result.removals.append(match.full)
        }

        // 8. Uhrzeit (für Erinnerungen)
        if let match = match(#"\b(?:um\s+)?(\d{1,2})(?::(\d{2}))?\s*uhr\b"#, in: text)
            ?? match(#"\bum\s+(\d{1,2})(?::(\d{2}))?\b"#, in: text)
            ?? match(#"\b(\d{1,2}):(\d{2})\b"#, in: text) {
            if let hour = Int(match.groups[0]), (0...23).contains(hour) {
                let minute = match.groups.count > 1 ? Int(match.groups[1]) ?? 0 : 0
                if (0...59).contains(minute) {
                    result.hasTime = true
                    result.removals.append(match.full)
                    result.date = DateKit.calendar.date(
                        bySettingHour: hour,
                        minute: minute,
                        second: 0,
                        of: result.date ?? today
                    )
                }
            }
        }

        return result
    }

    // MARK: Fach

    struct SubjectResult {
        var subject: Subject?
        var remaining: String
    }

    static func resolveSubject(in text: String, subjects: [Subject]) -> SubjectResult {
        let compactText = compact(text)
        var best: (subject: Subject, matched: String, score: Int)?
        for subject in subjects where !subject.isArchived {
            let name = subject.name.trimmingCharacters(in: .whitespaces)
            let code = subject.shortCode.trimmingCharacters(in: .whitespaces)
            var score = 0
            var matched = ""

            if name.count >= 2, contains(NSRegularExpression.escapedPattern(for: name), in: text) {
                score = 100 + name.count
                matched = name
            } else if code.count >= 2, containsWord(code, in: text) {
                score = 80 + code.count
                matched = code
            } else if compactText.contains(compact(name)), name.count >= 4 {
                score = 70 + name.count
                matched = name
            } else if let token = text.split(whereSeparator: { $0.isWhitespace })
                .map(String.init)
                .first(where: { $0.count >= 4 && name.lowercased().hasPrefix($0.lowercased()) }) {
                score = 40
                matched = token
            }

            if score > (best?.score ?? 0) {
                best = (subject, matched, score)
            }
        }
        guard let best else { return SubjectResult(subject: nil, remaining: text) }
        let remaining = text.replacingOccurrences(of: best.matched, with: " ", options: .caseInsensitive)
        return SubjectResult(subject: best.subject, remaining: remaining)
    }

    // MARK: Titel

    static func cleanedTitle(
        _ working: String,
        original: String,
        kind: SmartEntryKind,
        subjectName: String
    ) -> String {
        var text = working

        let leading = #"^\s*(?:bitte\s+|ich\s+muss\s+|muss\s+)?(?:prüfung|pruefung|klausur|klassenarbeit|schulaufgabe|test|hausaufgaben?|hausi|hü|hue|aufgaben?|to-?do|erinnerung|notiz|mitschrift|unterrichtsinhalt|prüfungsvorbereitung|pruefungsvorbereitung|lernzettel|lernaufgabe|denk\s+daran|nicht\s+vergessen|erinnere\s+mich)\b\s*[:\-–]?\s*"#
        text = replace(leading, in: text, with: "")

        let connective = #"^\s*(?:am|bis|für|fuer|zu|zum|zur|in|um|den|dem|der|die|das|wegen)\s+"#
        for _ in 0..<2 {
            text = replace(connective, in: text, with: "")
        }

        let trailingVerbs = #"\s*\b(?:behandelt|durchgenommen|gemacht|gelernt|notiert|erstellen|vorbereiten|fertig\s+machen|erledigen)\s*$"#
        let stripped = replace(trailingVerbs, in: text, with: "")
        if !stripped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = stripped
        }

        let trailingConnectives = #"\s*\b(?:bis|am|um|für|fuer|zu|zum|zur|in)\s*$"#
        let withoutTrailing = replace(trailingConnectives, in: text, with: "")
        if !withoutTrailing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = withoutTrailing
        }

        text = collapse(text)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " -–—,.;:!?"))

        if text.isEmpty {
            text = kind.title
            if kind == .exam, !subjectName.isEmpty {
                text += " \(subjectName)"
            }
        }
        if text.isEmpty {
            text = String(original.prefix(80))
        }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    // MARK: Helfer

    static func contains(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func containsWord(_ word: String, in text: String) -> Bool {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: word))\\b"
        return contains(pattern, in: text)
    }

    private static func match(_ pattern: String, in text: String) -> (full: String, groups: [String])? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let result = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String] = []
        if result.numberOfRanges > 1 {
            for index in 1..<result.numberOfRanges {
                let range = result.range(at: index)
                groups.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
        }
        return (ns.substring(with: result.range), groups)
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let ns = text as NSString
        return regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: template
        )
    }

    private static func collapse(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private static func compact(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: #"[\s\-–—/]"#, with: "", options: .regularExpression)
    }

    private static func makeDate(year: Int, month: Int, day: Int) -> Date? {
        DateKit.calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func monthNumber(_ raw: String) -> Int? {
        let value = raw.lowercased().replacingOccurrences(of: ".", with: "")
        let months = [
            "januar": 1, "jan": 1, "februar": 2, "feb": 2,
            "märz": 3, "maerz": 3, "mär": 3, "april": 4, "apr": 4,
            "mai": 5, "juni": 6, "jun": 6, "juli": 7, "jul": 7,
            "august": 8, "aug": 8, "september": 9, "sept": 9,
            "oktober": 10, "okt": 10, "november": 11, "nov": 11,
            "dezember": 12, "dez": 12
        ]
        return months[value]
    }

    private static func weekdayNumber(_ raw: String) -> Int? {
        switch raw.lowercased() {
        case "montag": return 1
        case "dienstag": return 2
        case "mittwoch": return 3
        case "donnerstag": return 4
        case "freitag": return 5
        case "samstag": return 6
        case "sonntag": return 7
        default: return nil
        }
    }

    private static func nextMonday(after date: Date) -> Date {
        let current = DateKit.weekdayNumber(date)
        let offset = current == 1 ? 7 : 8 - current
        return DateKit.adding(days: offset, to: DateKit.startOfDay(date))
    }

    private static func weekdayDate(_ weekday: Int, modifier: String, now: Date) -> Date {
        let today = DateKit.startOfDay(now)
        let current = DateKit.weekdayNumber(today)
        switch modifier {
        case "nächsten", "naechsten", "kommenden":
            let monday = nextMonday(after: today)
            return DateKit.adding(days: weekday - 1, to: monday)
        case "diesen", "diese":
            let difference = weekday - current
            return DateKit.adding(days: difference >= 0 ? difference : difference + 7, to: today)
        default:
            var difference = weekday - current
            if difference < 0 { difference += 7 }
            return DateKit.adding(days: difference, to: today)
        }
    }

    private static func number(_ raw: String) -> Int? {
        let value = raw.lowercased()
        if let number = Int(value) { return number }
        let words = [
            "ein": 1, "einer": 1, "einem": 1, "einen": 1,
            "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "fuenf": 5,
            "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10,
            "vierzehn": 14
        ]
        return words[value]
    }
}

// MARK: - Speichern

struct SmartEntryResult {
    var kind: SmartEntryKind
    var id: UUID
    var isDuplicate: Bool
}

/// Legt genau einen Datensatz im passenden bestehenden Modell an. Vorher wird
/// auf offensichtliche Duplikate geprüft.
enum SmartEntryCommitter {
    @discardableResult
    static func save(
        _ draft: SmartEntryDraft,
        in store: SchoolStore,
        now: Date = Date()
    ) -> SmartEntryResult? {
        guard draft.canSave, let title = draft.trimmedTitle.nonEmpty else { return nil }

        switch draft.kind {
        case .exam:
            guard let subjectID = draft.subjectID, let date = draft.date else { return nil }
            if let existing = store.data.exams.first(where: {
                $0.subjectID == subjectID
                    && $0.date == date
                    && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
            }) {
                return SmartEntryResult(kind: .exam, id: existing.id, isDuplicate: true)
            }
            let exam = Exam(
                title: title,
                subjectID: subjectID,
                date: date,
                kind: draft.examKind,
                topics: "",
                preparation: "",
                notes: draft.details
            )
            store.upsert(exam, in: \.exams)
            store.log("Prüfung „\(title)“ aus intelligenter Eingabe angelegt", symbol: "doc.text.fill")
            return SmartEntryResult(kind: .exam, id: exam.id, isDuplicate: false)

        case .homework, .task:
            let kind: AssignmentKind = draft.kind == .homework ? .homework : .task
            if let existing = store.data.assignments.first(where: {
                $0.kind == kind
                    && $0.subjectID == draft.subjectID
                    && sameDay($0.dueDate, draft.date)
                    && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
            }) {
                return SmartEntryResult(kind: draft.kind, id: existing.id, isDuplicate: true)
            }
            var assignment = Assignment(
                title: title,
                details: draft.details,
                kind: kind,
                subjectID: draft.subjectID,
                dueDate: draft.date.map { DateKit.startOfDay($0) },
                priority: draft.priority
            )
            assignment.estimatedMinutes = 0
            store.upsert(assignment, in: \.assignments)
            store.log("\(kind.title) „\(title)“ aus intelligenter Eingabe angelegt", symbol: "checklist")
            return SmartEntryResult(kind: draft.kind, id: assignment.id, isDuplicate: false)

        case .reminder:
            let day = draft.date ?? DateKit.startOfDay(now)
            let date = draft.hasTime
                ? day
                : DateKit.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            if let existing = store.data.events.first(where: {
                $0.subjectID == draft.subjectID
                    && sameDay($0.date, day)
                    && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
            }) {
                return SmartEntryResult(kind: .reminder, id: existing.id, isDuplicate: true)
            }
            let event = PersonalEvent(
                title: title,
                date: date,
                isAllDay: !draft.hasTime,
                kind: .personal,
                subjectID: draft.subjectID,
                note: draft.details
            )
            store.upsert(event, in: \.events)
            store.log("Erinnerung „\(title)“ angelegt", symbol: "bell.fill")
            return SmartEntryResult(kind: .reminder, id: event.id, isDuplicate: false)

        case .studyTask:
            let start = DateKit.startOfDay(now)
            let end = draft.date.map { DateKit.startOfDay($0) } ?? DateKit.adding(days: 7, to: start)
            if let existing = store.data.studyPlans.first(where: {
                $0.subjectID == draft.subjectID
                    && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
            }) {
                return SmartEntryResult(kind: .studyTask, id: existing.id, isDuplicate: true)
            }
            let plan = StudyPlan(
                title: title,
                subjectID: draft.subjectID,
                startDate: start,
                endDate: max(end, start),
                blocks: [StudyBlock(date: start, minutes: 45, topic: title)]
            )
            store.upsert(plan, in: \.studyPlans)
            store.log("Lernaufgabe „\(title)“ angelegt", symbol: "book.closed.fill")
            return SmartEntryResult(kind: .studyTask, id: plan.id, isDuplicate: false)

        default:
            let category = draft.kind.noteCategory ?? .note
            if let existing = store.data.notes.first(where: {
                $0.subjectID == draft.subjectID
                    && sameDay($0.date, draft.date)
                    && $0.title.compare(title, options: .caseInsensitive) == .orderedSame
            }) {
                return SmartEntryResult(kind: draft.kind, id: existing.id, isDuplicate: true)
            }
            let note = Note(
                title: title,
                body: draft.details.isEmpty ? draft.rawInput : draft.details,
                subjectID: draft.subjectID,
                date: draft.date,
                category: category,
                lessonID: draft.lessonID,
                lessonContext: draft.lessonContextText
            )
            store.upsert(note, in: \.notes)
            store.log("\(category.title) „\(title)“ angelegt", symbol: category.symbol)
            return SmartEntryResult(kind: draft.kind, id: note.id, isDuplicate: false)
        }
    }

    private static func sameDay(_ lhs: Date?, _ rhs: Date?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (left?, right?): return DateKit.isSameDay(left, right)
        default: return false
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
