import SwiftUI
import AppKit

enum QuickEntryKind: String, CaseIterable, Identifiable {
    case task, homework, note, event
    var id: String { rawValue }
    var title: String {
        switch self {
        case .task: return "Aufgabe"
        case .homework: return "Hausaufgabe"
        case .note: return "Notiz"
        case .event: return "Termin"
        }
    }
    var symbol: String {
        switch self {
        case .task: return "checklist"
        case .homework: return "pencil.and.list.clipboard"
        case .note: return "note.text"
        case .event: return "calendar"
        }
    }
}

struct QuickEntryDraft {
    var kind: QuickEntryKind = .task
    var title = ""
    var subjectID: UUID?
    var date: Date?
    var priority: TaskPriority = .medium
    var details = ""
}

enum QuickEntryParser {
    static func parse(_ input: String, store: SchoolStore, now: Date = Date()) -> QuickEntryDraft {
        var draft = QuickEntryDraft()
        var working = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = working.lowercased()

        if lower.contains("notiz") {
            draft.kind = .note
        } else if lower.contains("hausaufgab") || lower.contains("hausi") || lower.contains(" hÜ") || lower.contains(" hü") {
            draft.kind = .homework
        } else if lower.contains("termin") || lower.contains("treffen") || lower.contains("meeting") {
            draft.kind = .event
        } else {
            draft.kind = .task
        }

        if lower.contains("wichtig") || lower.contains("dringend") || lower.contains("!!") || lower.contains("asap") {
            draft.priority = .high
        } else if lower.contains("irgendwann") || lower.contains("später") || lower.contains("spaeter") {
            draft.priority = .low
        }

        var day: Date?
        var time: Date?

        if let match = firstMatch(#"(\d{1,2}):(\d{2})"#, in: working), match.groups.count == 2,
           let hour = Int(match.groups[0]), let minute = Int(match.groups[1]),
           (0...23).contains(hour), (0...59).contains(minute) {
            time = DateKit.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: DateKit.startOfDay(now))
            working = working.replacingOccurrences(of: match.full, with: "")
        } else if let match = firstMatch(#"um\s+(\d{1,2})\s*uhr"#, in: working, caseInsensitive: true),
                  let hour = Int(match.groups[0]) {
            time = DateKit.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: DateKit.startOfDay(now))
            working = working.replacingOccurrences(of: match.full, with: "")
        }

        let weekdayNames = ["montag", "dienstag", "mittwoch", "donnerstag", "freitag", "samstag", "sonntag"]
        if let index = weekdayNames.firstIndex(where: { lower.contains($0) }) {
            day = nextWeekday(index + 1, from: now)
        } else if lower.contains("übermorgen") || lower.contains("uebermorgen") {
            day = DateKit.adding(days: 2, to: DateKit.startOfDay(now))
        } else if lower.contains("morgen") && !lower.contains("vormittag") {
            day = DateKit.adding(days: 1, to: DateKit.startOfDay(now))
        } else if lower.contains("heute") {
            day = DateKit.startOfDay(now)
        } else if let match = firstMatch(#"in\s+(\d{1,2})\s+tagen"#, in: working, caseInsensitive: true),
                  let days = Int(match.groups[0]) {
            day = DateKit.adding(days: days, to: DateKit.startOfDay(now))
        } else if let match = firstMatch(#"(\d{1,2})\.(\d{1,2})\.(\d{2,4})?"#, in: working) {
            let dayValue = Int(match.groups[0]) ?? 1
            let monthValue = Int(match.groups[1]) ?? 1
            var year = DateKit.calendar.component(.year, from: now)
            if match.groups.count > 2, let parsedYear = Int(match.groups[2]) {
                year = parsedYear < 100 ? 2000 + parsedYear : parsedYear
            }
            var components = DateComponents()
            components.year = year
            components.month = monthValue
            components.day = dayValue
            if let date = DateKit.calendar.date(from: components), date >= DateKit.startOfDay(now) {
                day = date
            } else if let date = DateKit.calendar.date(from: DateComponents(year: year + 1, month: monthValue, day: dayValue)) {
                day = date
            }
            working = working.replacingOccurrences(of: match.full, with: "")
        }

        if draft.kind == .event, let time {
            day = day ?? DateKit.startOfDay(now)
            draft.date = DateKit.combine(day: day ?? now, time: time)
        } else {
            draft.date = day
        }

        // Fach erkennen und aus dem Titel entfernen
        let subjectCandidates = store.data.subjects.filter { !$0.isArchived }
        for subject in subjectCandidates {
            let name = subject.name.lowercased()
            let code = subject.shortCode.lowercased()
            var matched: String?
            if code.count >= 3, wordContains(working, code) {
                matched = code
            } else if working.lowercased().contains(name) {
                matched = subject.name
            } else if let word = working.split(whereSeparator: { $0.isWhitespace })
                .map(String.init)
                .first(where: { $0.count >= 4 && name.hasPrefix($0.lowercased()) }) {
                matched = word
            }
            if let matched {
                draft.subjectID = subject.id
                if let range = working.range(of: matched, options: .caseInsensitive) {
                    working.removeSubrange(range)
                }
                break
            }
        }

        let keywords = #"\b(bitte|wichtig|dringend|hausaufgaben?|hausi|aufgabe|notiz|termin|bis|am|um|für|fuer|in)\b"#
        if let regex = try? NSRegularExpression(pattern: keywords, options: .caseInsensitive) {
            working = regex.stringByReplacingMatches(in: working, range: NSRange(location: 0, length: (working as NSString).length), withTemplate: " ")
        }
        // Übrig gebliebene Wochentage entfernen
        for name in weekdayNames {
            working = working.replacingOccurrences(of: name, with: "", options: .caseInsensitive)
            working = working.replacingOccurrences(of: name.capitalized, with: "", options: .caseInsensitive)
        }
        working = working.replacingOccurrences(of: "übermorgen", with: "", options: .caseInsensitive)
        working = working.replacingOccurrences(of: "morgen", with: "", options: .caseInsensitive)
        working = working.replacingOccurrences(of: "heute", with: "", options: .caseInsensitive)
        working = collapseSpaces(working)
        working = working.trimmingCharacters(in: CharacterSet(charactersIn: " -–—,.;:!?"))
        if working.isEmpty {
            working = input.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        draft.title = working.prefix(1).uppercased() + working.dropFirst()
        return draft
    }

    private static func nextWeekday(_ weekday: Int, from date: Date) -> Date {
        let current = DateKit.weekdayNumber(date)
        var difference = weekday - current
        if difference < 0 { difference += 7 }
        return DateKit.adding(days: difference, to: DateKit.startOfDay(date))
    }

    private static func wordContains(_ text: String, _ word: String) -> Bool {
        text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func collapseSpaces(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    private static func firstMatch(_ pattern: String, in text: String, caseInsensitive: Bool = false) -> (full: String, groups: [String])? {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String] = []
        if match.numberOfRanges > 1 {
            for index in 1..<match.numberOfRanges {
                let range = match.range(at: index)
                groups.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
        }
        return (ns.substring(with: match.range), groups)
    }
}

struct QuickEntryView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""
    @State private var draft = QuickEntryDraft()
    @State private var hasParsed = false
    @State private var includeDate = false
    @State private var date = Date()
    @State private var showDetails = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Label("Schnelleingabe", systemImage: "bolt.fill")
                    .font(SWFont.sectionTitle)
                    .foregroundStyle(.primary)
                Spacer()
                Text("⌥⌘N")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.swInset, in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }

            TextField("z. B. Mathe Hausaufgaben bis Freitag", text: $input)
                .textFieldStyle(.plain)
                .font(.system(size: 18, weight: .medium))
                .padding(.horizontal, SWSpacing.md)
                .padding(.vertical, SWSpacing.sm)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                        .strokeBorder(Color.swStroke, lineWidth: 1)
                )
                .focused($focused)
                .onChange(of: input) { _, newValue in
                    guard !newValue.trimmingCharacters(in: .whitespaces).isEmpty else {
                        hasParsed = false
                        return
                    }
                    let parsed = QuickEntryParser.parse(newValue, store: store)
                    draft = parsed
                    hasParsed = true
                    if let parsedDate = parsed.date {
                        includeDate = true
                        date = parsedDate
                    } else {
                        includeDate = parsed.kind == .event
                    }
                }
                .onSubmit { save() }

            if hasParsed {
                kindPicker
                fields
            } else {
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    Text("Erkennt Datum, Fach und Priorität automatisch.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.xs) {
                        example("Mathe Hausaufgaben bis Freitag")
                        example("Notiz Subnetting morgen")
                        example("Termin Prüfungsvorbereitung um 16:00")
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, SWSpacing.sm)
            }

            Spacer(minLength: 0)

            if hasParsed {
                HStack {
                    Text("↩ zum Speichern")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button("Abbrechen") { dismiss() }
                        .buttonStyle(SWSecondaryButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Button("Anlegen") { save() }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                        .keyboardShortcut(.defaultAction)
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 600)
        .frame(minHeight: 460, alignment: .top)
        .background(Color.swCanvas)
        .onAppear { focused = true }
    }

    private var kindPicker: some View {
        HStack(spacing: SWSpacing.xs) {
            ForEach(QuickEntryKind.allCases) { kind in
                Button {
                    draft.kind = kind
                    if kind == .event { includeDate = true }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: kind.symbol)
                            .font(.system(size: 10, weight: .semibold))
                        Text(kind.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .foregroundStyle(draft.kind == kind ? Color.white : Color.primary)
                    .background(draft.kind == kind ? store.accentColor : Color.swSurface, in: Capsule())
                    .overlay(Capsule().strokeBorder(draft.kind == kind ? Color.clear : Color.swStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private var fields: some View {
        VStack(spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.sm) {
                Text("Titel")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 74, alignment: .leading)
                TextField("Titel", text: $draft.title)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack(spacing: SWSpacing.sm) {
                Text("Fach")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 74, alignment: .leading)
                Picker("Fach", selection: $draft.subjectID) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if draft.kind != .note {
                HStack(spacing: SWSpacing.sm) {
                    Text("Datum")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 74, alignment: .leading)
                    Toggle("Mit Datum", isOn: $includeDate)
                        .toggleStyle(.checkbox)
                    if includeDate {
                        DatePicker("", selection: $date, displayedComponents: draft.kind == .event ? [.date, .hourAndMinute] : [.date])
                            .labelsHidden()
                            .datePickerStyle(.compact)
                    }
                    Spacer()
                }
                if draft.kind != .event {
                    HStack(spacing: SWSpacing.sm) {
                        Text("Priorität")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 74, alignment: .leading)
                        Picker("Priorität", selection: $draft.priority) {
                            ForEach(TaskPriority.allCases) { priority in
                                Text(priority.title).tag(priority)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                        Spacer()
                    }
                }
            }

            HStack(alignment: .top, spacing: SWSpacing.sm) {
                Text("Details")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 74, alignment: .leading)
                    .padding(.top, 5)
                TextField("Optional", text: $draft.details, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }
        }
    }

    private func example(_ text: String) -> some View {
        Button(text) {
            input = text
        }
        .buttonStyle(.plain)
        .font(SWFont.tiny)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.swSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.swStroke, lineWidth: 1))
    }

    private func save() {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let due = includeDate ? date : nil
        switch draft.kind {
        case .task, .homework:
            var assignment = Assignment(
                title: title,
                details: draft.details,
                kind: draft.kind == .homework ? .homework : .task,
                subjectID: draft.subjectID,
                dueDate: due,
                priority: draft.priority
            )
            assignment.estimatedMinutes = 0
            store.upsert(assignment, in: \.assignments)
            store.log("\(draft.kind.title) „\(title)“ angelegt", symbol: draft.kind.symbol)
            app.showToast("\(draft.kind.title) angelegt")
        case .note:
            let note = Note(title: title, body: draft.details, subjectID: draft.subjectID)
            store.upsert(note, in: \.notes)
            store.log("Notiz „\(title)“ angelegt", symbol: "note.text")
            app.showToast("Notiz angelegt")
        case .event:
            let event = PersonalEvent(title: title, date: due ?? Date(), isAllDay: false, subjectID: draft.subjectID, note: draft.details)
            store.upsert(event, in: \.events)
            store.log("Termin „\(title)“ angelegt", symbol: "calendar")
            app.showToast("Termin angelegt")
        }
        NotificationCenterService.shared.reschedule(store: store)
        store.saveImmediately()
        input = ""
        hasParsed = false
        dismiss()
    }
}

// MARK: - Menüleisten-Assistent

/// Der Unterricht, der gerade läuft – Grundlage für kontextbezogene Notizen.
/// Bewusst außerhalb von SwiftUI, damit die Erkennung testbar bleibt.
struct LessonContext: Equatable, Identifiable {
    var lessonID: UUID
    var subjectID: UUID
    var subjectName: String
    var subjectCode: String
    var teacher: String
    var room: String
    var date: Date
    var startMinutes: Int
    var endMinutes: Int
    var lessonNumber: Int
    var lessonCount: Int

    var id: UUID { lessonID }

    var timeRange: String { "\(DateKit.time(startMinutes)) – \(DateKit.time(endMinutes))" }

    var roomAndTime: String {
        var parts: [String] = []
        if !room.isEmpty { parts.append("Raum \(room)") }
        parts.append(timeRange)
        return parts.joined(separator: " · ")
    }

    var dateLabel: String { DateKit.format(date, choice: .ddMMyyyy) }

    var smartContext: SmartEntryContext {
        SmartEntryContext(
            lessonID: lessonID,
            subjectID: subjectID,
            subjectName: subjectName,
            room: room,
            timeRange: timeRange,
            date: date
        )
    }

    var lessonLabel: String {
        lessonCount > 1 ? "\(lessonNumber). Stunde von \(lessonCount)" : "Einzige Stunde"
    }

    /// Derzeit laufende, nicht ausgefallene Stunde des Tages.
    static func current(store: SchoolStore, now: Date = Date()) -> LessonContext? {
        let lessons = store.lessons(on: now).filter { $0.kind != .cancelled }
        let minute = DateKit.minutesOfDay(now)
        guard let index = lessons.firstIndex(where: { $0.startMinutes <= minute && minute < $0.endMinutes }) else {
            return nil
        }
        let lesson = lessons[index]
        return LessonContext(
            lessonID: lesson.id,
            subjectID: lesson.subjectID,
            subjectName: store.subjectName(lesson.subjectID),
            subjectCode: store.subjectCode(lesson.subjectID),
            teacher: store.teacherName(lesson.teacherID),
            room: lesson.room,
            date: DateKit.startOfDay(now),
            startMinutes: lesson.startMinutes,
            endMinutes: lesson.endMinutes,
            lessonNumber: index + 1,
            lessonCount: lessons.count
        )
    }
}

enum QuickNoteKind: String, CaseIterable, Identifiable {
    case note, task

    var id: String { rawValue }

    var title: String {
        switch self {
        case .note: return "Notiz"
        case .task: return "Aufgabe"
        }
    }

    var symbol: String {
        switch self {
        case .note: return "note.text"
        case .task: return "checklist"
        }
    }
}

/// Eingabezustand der Menüleisten-Schnellnotiz.
struct QuickNoteDraft: Equatable {
    var kind: QuickNoteKind = .note
    var text = ""
    var subjectID: UUID?
    var category: NoteCategory = .note
    var includeDate = true
    var date = Date()
    var linkLesson = true
}

enum QuickNoteOutcome {
    case note(Note)
    case task(Assignment)
}

/// Speichert Schnellnotizen und -aufgaben aus der Menüleiste. Bewusst
/// außerhalb der View, damit der Speichervorgang ohne UI getestet werden kann.
enum MenuBarQuickNote {
    /// Kompatibler Einstieg für einfache Notizen (bestehende Tests).
    @discardableResult
    static func save(text: String, subjectID: UUID?, date: Date?, in store: SchoolStore) -> Note? {
        var draft = QuickNoteDraft()
        draft.text = text
        draft.subjectID = subjectID
        draft.includeDate = date != nil
        draft.date = date ?? Date()
        guard case .note(let note)? = save(draft: draft, context: nil, in: store) else { return nil }
        return note
    }

    @discardableResult
    static func save(
        draft: QuickNoteDraft,
        context: LessonContext?,
        now: Date = Date(),
        in store: SchoolStore
    ) -> QuickNoteOutcome? {
        let trimmed = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let firstLine = trimmed.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? trimmed
        let title = String(firstLine.prefix(90))
        let linkedLesson = draft.linkLesson ? context : nil
        let date = draft.includeDate ? DateKit.startOfDay(draft.date) : nil

        switch draft.kind {
        case .task:
            var assignment = Assignment(
                title: title,
                details: trimmed,
                kind: .task,
                subjectID: draft.subjectID,
                dueDate: date,
                priority: .medium
            )
            assignment.estimatedMinutes = 0
            store.upsert(assignment, in: \.assignments)
            store.log("Aufgabe „\(title)“ aus der Menüleiste angelegt", symbol: "checklist")
            store.saveImmediately()
            return .task(assignment)

        case .note:
            let note = Note(
                title: title,
                body: trimmed,
                subjectID: draft.subjectID,
                date: date,
                category: draft.category,
                lessonID: linkedLesson?.lessonID,
                lessonContext: linkedLesson.map { "\($0.subjectName) · \($0.roomAndTime)" } ?? ""
            )
            store.upsert(note, in: \.notes)
            store.log("Notiz „\(title)“ aus der Menüleiste angelegt", symbol: "note.text")
            store.saveImmediately()
            return .note(note)
        }
    }
}

/// Kompaktes Eingabefenster im Menüleisten-Popup – ohne zusätzliche Navigation.
struct QuickNoteComposer: View {
    @Environment(SchoolStore.self) private var store
    @Binding var draft: QuickNoteDraft
    let context: LessonContext?
    var onSave: () -> Void
    var onCancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let context {
                contextCard(context)
            }

            TextField("Aufgabe, Inhalt oder Hinweis …", text: $draft.text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(SWFont.caption)
                .lineLimit(3...6)
                .padding(7)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .strokeBorder(Color.swStroke)
                )
                .focused($focused)

            HStack(spacing: 5) {
                Picker("Fach", selection: $draft.subjectID) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: draft.kind == .note ? 138 : .infinity)

                if draft.kind == .note {
                    Picker("Kategorie", selection: $draft.category) {
                        ForEach(NoteCategory.allCases) { category in
                            Text(category.title).tag(category)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 6) {
                Picker("Art", selection: $draft.kind) {
                    ForEach(QuickNoteKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)

                Toggle("Datum", isOn: $draft.includeDate)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))

                if draft.includeDate {
                    DatePicker("", selection: $draft.date, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Button("Abbrechen", action: onCancel)
                    .buttonStyle(.link)
                    .font(SWFont.tiny)
                Button(draft.kind == .task ? "Aufgabe anlegen" : "Speichern", action: onSave)
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(8)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .onAppear { focused = true }
        .onChange(of: draft.subjectID) { _, newValue in
            guard let context else { return }
            draft.linkLesson = newValue == context.subjectID
        }
        .onChange(of: draft.kind) { _, newValue in
            if newValue == .task { draft.category = .task } else if draft.category == .task { draft.category = .note }
        }
    }

    private func contextCard(_ context: LessonContext) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(store.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(context.subjectName)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text("\(context.roomAndTime) · \(context.dateLabel)")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
            if draft.kind == .note {
                Toggle("Stunde", isOn: $draft.linkLesson)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 9))
                    .help("Notiz mit dieser Unterrichtsstunde verknüpfen")
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(store.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

struct MenuBarView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis
    @Environment(\.openWindow) private var openWindow

    /// Dauerhaft sichtbare intelligente Eingabe. Die Schnellaktionen ersetzen
    /// nur den Einstieg (Typ/Fach/Datum), nie den Parser.
    @State private var quickNoteDraft = SmartEntryDraft()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
        .padding(SWSpacing.md)
        .frame(width: 364)
        .onAppear {
            WindowBridge.shared.openMainWindow = { openWindow(id: "main") }
            WindowBridge.shared.openQuickEntry = { openWindow(id: "quickEntry") }
            applyMenuBarSeed()
        }
        .onChange(of: app.menuBarInputSeed) { _, _ in applyMenuBarSeed() }
        .onReceive(NotificationCenter.default.publisher(for: .swTestCommitMenuBar)) { _ in
            saveQuickNote(quickNoteDraft)
        }
        .onReceive(NotificationCenter.default.publisher(for: .swTestOpenMain)) { _ in
            MenuBarAutomation.log("SWSW openMain received")
            openMain()
        }
    }

    private func applyMenuBarSeed() {
        guard let seed = app.menuBarInputSeed else { return }
        quickNoteDraft = SmartEntryDraft()
        quickNoteDraft.rawInput = seed
        app.menuBarInputSeed = nil
    }

    /// Bewusst ohne `ScrollView`: Ein `MenuBarExtra` im `.window`-Stil misst
    /// seine Höhe am idealen Inhalt. Eine ScrollView hat keine eigene ideale
    /// Höhe und kollabierte dadurch auf 0 – das Popup zeigte nur den leeren
    /// Rahmen. Der Inhalt ist begrenzt (maximal drei Änderungen, zwei
    /// Aufgaben) und wächst mit Schnellnotiz und Vertretungen dynamisch mit.
    private func content(now: Date) -> some View {
        let status = MenuBarTimeline.build(store: store, now: now)
        let context = LessonContext.current(store: store, now: now)
        return VStack(alignment: .leading, spacing: SWSpacing.sm) {
            header(now: now)
            phaseCard(status.phase, now: now)

            if status.hasChanges {
                changesSection(status.changes)
            }

            quickAccess
            quickNoteSection(context: context)

            Divider()
            footer
        }
        .padding(.bottom, 2)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Kopf

    private func header(now: Date) -> some View {
        let progress = store.schoolDayProgress(at: now)
        return HStack(spacing: SWSpacing.xs) {
            VStack(alignment: .leading, spacing: 1) {
                Text("SCHULWERK")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Text(store.data.student.displayName)
                    .font(SWFont.bodyStrong)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: SWSpacing.xs)
            if store.effectiveAppBehavior.showSyncStatus {
                MenuBarSyncIndicator()
            }
            Text(progress.timeRangeText)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
                .help(progress.label(at: now))
                .accessibilityLabel(progress.label(at: now))
            schoolDayProgressRing(progress: progress, now: now)
        }
    }

    /// Der Ring zeigt den Fortschritt des Schultags vom Beginn der ersten bis
    /// zum Ende der letzten Stunde. Der Ausbildungsfortschritt bleibt separat
    /// im Dashboard und in der Seitenleiste sichtbar.
    private func schoolDayProgressRing(progress: SchoolDayProgress, now: Date) -> some View {
        let tint = progress.hasLessons ? store.accentColor : Color.secondary
        return ZStack {
            SWRing(progress: progress.fraction(at: now), tint: tint, lineWidth: 4)
            Text(progress.shortText(at: now))
                .font(.system(size: 7, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(width: 28, height: 28)
        .help(progress.label(at: now))
        .accessibilityLabel(progress.label(at: now))
    }

    // MARK: - Aktueller Zustand

    private func phaseCard(_ phase: MenuBarPhase, now: Date) -> some View {
        let tint = phaseTint(phase)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: phase.symbol)
                    .font(.system(size: 10, weight: .bold))
                Text(phase.eyebrow)
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                Spacer()
                if case .inLesson(let current, _) = phase {
                    Text("\(remainingMinutes(of: current, now: now)) Min. übrig")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(tint)

            Text(phase.headline(now: now))
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.primary)
                .lineLimit(2)

            Text(phase.detail)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if case .inLesson(let current, _) = phase {
                GeometryReader { proxy in
                    let total = max(1, current.end.timeIntervalSince(current.start))
                    let elapsed = min(total, max(0, now.timeIntervalSince(current.start)))
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.opacity(0.16))
                        Capsule().fill(tint).frame(width: proxy.size.width * elapsed / total)
                    }
                }
                .frame(height: 4)
                .padding(.top, 2)
            }

            if let next = phase.nextLesson, !phase.showsNextInline {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Text("Danach: \(next.subject)")
                        .font(SWFont.caption) + Text(next.room.isEmpty ? "" : " · Raum \(next.room)")
                        .font(SWFont.caption)
                    Text(next.timeRange)
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 1)
        )
    }

    private func remainingMinutes(of lesson: MenuBarLesson, now: Date) -> Int {
        max(0, Int(ceil(lesson.end.timeIntervalSince(now) / 60)))
    }

    private func phaseTint(_ phase: MenuBarPhase) -> Color {
        switch phase {
        case .inLesson: return store.accentColor
        case .breakUntil, .beforeSchool: return .teal
        case .finished: return .indigo
        case .noLessonsToday: return .secondary
        case .noSchool: return .orange
        }
    }

    // MARK: - Vertretungen

    private func changesSection(_ changes: [WebUntisChange]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Heute geändert")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Alle") {
                    app.section = .substitutions
                    openMain()
                }
                .buttonStyle(.link)
                .font(SWFont.tiny)
            }
            ForEach(changes.prefix(3)) { change in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: change.kind.symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(change.kind.menuTint)
                        .frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(change.headline)
                                .font(SWFont.caption)
                                .lineLimit(2)
                            if change.isNew {
                                Text("NEU")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(change.kind.menuTint, in: Capsule())
                            }
                        }
                        Text("\(change.timeRange) · \(change.detail.isEmpty ? change.kind.title : change.detail)")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(6)
                .background(change.kind.menuTint.opacity(0.07), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            }
        }
    }

    // MARK: - Schnellzugriff

    private var quickAccess: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let exam = store.upcomingExams.first {
                Button {
                    app.section = .exams
                    openMain()
                } label: {
                    quickRow(
                        symbol: "doc.text.fill",
                        tint: .pink,
                        title: exam.title,
                        detail: "\(DateKit.relativeShort(exam.date)) · \(store.subjectName(exam.subjectID))"
                    )
                }
                .buttonStyle(.plain)
            }

            ForEach(store.openAssignments.prefix(2)) { task in
                Button {
                    app.section = .tasks
                    openMain()
                } label: {
                    quickRow(
                        symbol: task.isOverdue ? "exclamationmark.circle.fill" : "circle",
                        tint: task.isOverdue ? .red : .blue,
                        title: task.title,
                        detail: task.dueDate.map { DateKit.relativeShort($0) } ?? "Ohne Termin"
                    )
                }
                .buttonStyle(.plain)
            }

            if store.upcomingExams.isEmpty && store.openAssignments.isEmpty {
                Text("Keine offenen Aufgaben oder Prüfungen.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 2)
            }
        }
    }

    private func quickRow(symbol: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 13)
            Text(title)
                .font(SWFont.caption)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(detail)
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    // MARK: - Schnellnotiz

    private func quickNoteSection(context: LessonContext?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(store.accentColor)
                Text("SCHNELLEINGABE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Spacer()
                if let context {
                    contextMenu(context)
                }
                Text("⏎")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .help("Eingabe mit Return anlegen")
            }

            SmartMenuBarComposer(
                draft: $quickNoteDraft,
                context: context?.smartContext,
                onSave: { saveQuickNote(quickNoteDraft) },
                onCancel: { resetComposer(context: context) }
            )

            HStack(spacing: 5) {
                quickActionButton(
                    title: context.map { $0.subjectCode.isEmpty ? $0.subjectName : $0.subjectCode } ?? "Fachnotiz",
                    symbol: "book.closed",
                    isProminent: context != nil,
                    action: { openComposer(kind: .note, category: .note, context: context) }
                )
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .help(context.map { "Notiz zu \($0.subjectName)" } ?? "Notiz zu einem Fach")

                quickActionButton(
                    title: "Allgemein",
                    symbol: "tray",
                    isProminent: false,
                    action: { openComposer(kind: .note, category: .note, context: nil) }
                )
                .help("Allgemeine Notiz ohne Fachbezug")

                quickActionButton(
                    title: "Aufgabe",
                    symbol: "checklist",
                    isProminent: false,
                    action: { openComposer(kind: .task, category: .task, context: context) }
                )
                .help("Aufgabe aus dem aktuellen Unterricht anlegen")
            }
        }
    }

    private func quickActionButton(
        title: String,
        symbol: String,
        isProminent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .foregroundStyle(isProminent ? Color.white : Color.primary)
            .background(isProminent ? store.accentColor : Color.swSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(isProminent ? Color.clear : Color.swStroke, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func contextMenu(_ context: LessonContext) -> some View {
        Menu {
            Button("Notiz zu \(context.subjectName)") {
                openComposer(kind: .note, category: .note, context: context)
            }
            Button("Aufgabe zu \(context.subjectName)") {
                openComposer(kind: .task, category: .task, context: context)
            }
            Divider()
            Button("Unterrichtsinhalt dokumentieren") {
                openComposer(kind: .note, category: .content, context: context)
            }
            Button("Prüfungsstoff vormerken") {
                openComposer(kind: .note, category: .examPreparation, context: context)
            }
            Divider()
            Button("Fachnotizen öffnen") {
                openSubjectNotes(context)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Aktionen zum laufenden Unterricht")
    }

    private func openComposer(kind: QuickNoteKind, category: NoteCategory, context: LessonContext?) {
        quickNoteDraft = seededDraft(
            kind: kind == .task ? .task : category.smartKind,
            category: category,
            context: context
        )
    }

    private func seededDraft(
        kind: SmartEntryKind,
        category: NoteCategory,
        context: LessonContext?
    ) -> SmartEntryDraft {
        var draft = SmartEntryDraft()
        draft.kind = kind
        draft.noteCategory = category
        if let context {
            draft.subjectID = context.subjectID
            draft.subjectName = store.subjectName(context.subjectID)
            draft.date = DateKit.startOfDay(Date())
            draft.lessonID = context.lessonID
            draft.lessonContextText = "\(context.subjectName) · \(context.roomAndTime)"
        } else if kind == .task {
            draft.date = DateKit.startOfDay(Date())
        }
        return draft
    }

    private func resetComposer(context: LessonContext?) {
        quickNoteDraft = seededDraft(kind: .note, category: .note, context: context)
    }

    private func saveQuickNote(_ draft: SmartEntryDraft) {
        guard draft.canSave, let result = SmartEntryCommitter.save(draft, in: store) else { return }
        if result.isDuplicate {
            app.showToast("Bereits vorhanden", symbol: "checkmark.circle")
        } else {
            app.showToast("\(draft.kind.title) angelegt", symbol: draft.kind.symbol)
        }
        if draft.kind.isNoteLike {
            app.notesSubjectFilter = draft.subjectID
            app.selectedNoteID = result.id
        }
        NotificationCenterService.shared.reschedule(store: store)
        store.saveImmediately()
        resetComposer(context: LessonContext.current(store: store))
    }

    private func openSubjectNotes(_ context: LessonContext) {
        app.notesSubjectFilter = context.subjectID
        app.selectedNoteID = nil
        app.section = .notes
        openMain()
    }

    // MARK: - Fußzeile

    private var footer: some View {
        VStack(alignment: .leading, spacing: 5) {
            if store.effectiveAppBehavior.backgroundMode {
                HStack(spacing: 4) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 8, weight: .semibold))
                    Text("SCHULWERK läuft im Hintergrund.")
                        .font(.system(size: 9))
                }
                .foregroundStyle(.tertiary)
            }

            HStack(spacing: SWSpacing.xs) {
                Button {
                    openMain()
                } label: {
                    Label("SCHULWERK öffnen", systemImage: "macwindow")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Spacer(minLength: 0)

                Menu {
                    Button("Einstellungen …") {
                        app.section = .settings
                        openMain()
                    }
                    Divider()
                    Button("SCHULWERK beenden", role: .destructive) {
                        NSApp.terminate(nil)
                    }
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Einstellungen oder SCHULWERK beenden")

                Button {
                    openWindow(id: "quickEntry")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Neu", systemImage: "plus")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            }
        }
    }

    private func openMain() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Zeigt ausschließlich während eines echten, nicht festhängenden Laufs einen
/// Ladeindikator. Als eigene View beobachtet sie `isSyncing` direkt – vorher
/// blieb der Indikator bis zum nächsten 30-Sekunden-Tick sichtbar.
private struct MenuBarSyncIndicator: View {
    @Environment(WebUntisCoordinator.self) private var webUntis

    var body: some View {
        Group {
            if webUntis.isSyncing {
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    if webUntis.syncIndicatorVisible() {
                        ProgressView()
                            .controlSize(.mini)
                            .help("WebUntis wird synchronisiert")
                    }
                }
            } else if webUntis.isConnected {
                Button {
                    Task { _ = await webUntis.syncNow(manual: true) }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("WebUntis jetzt synchronisieren")
            }
        }
    }
}

private extension MenuBarPhase {
    var symbol: String {
        switch self {
        case .inLesson: return "play.circle.fill"
        case .breakUntil: return "cup.and.saucer.fill"
        case .beforeSchool: return "clock.fill"
        case .finished: return "checkmark.seal.fill"
        case .noLessonsToday: return "calendar"
        case .noSchool: return "sun.max.fill"
        }
    }

    var eyebrow: String {
        switch self {
        case .inLesson: return "JETZT"
        case .breakUntil: return "PAUSE"
        case .beforeSchool: return "HEUTE"
        case .finished: return "FEIERABEND"
        case .noLessonsToday: return "HEUTE"
        case .noSchool: return "SCHULFREI"
        }
    }

    func headline(now: Date) -> String {
        switch self {
        case .inLesson(let current, _):
            return current.subject
        case .breakUntil(let until, _):
            return "Pause bis \(DateKit.time(DateKit.minutesOfDay(until)))"
        case .beforeSchool(let next):
            let minutes = max(0, Int(ceil(next.start.timeIntervalSince(now) / 60)))
            return minutes <= 30
                ? "Beginnt bald: \(next.subject)"
                : "Unterricht ab \(DateKit.time(next.startMinutes))"
        case .finished:
            return "Feierabend für heute"
        case .noLessonsToday:
            return "Heute kein Unterricht"
        case .noSchool:
            return "Kein Schultag"
        }
    }

    var detail: String {
        switch self {
        case .inLesson(let current, _):
            var parts: [String] = []
            if !current.room.isEmpty { parts.append("Raum \(current.room)") }
            if !current.teacher.isEmpty, current.teacher != "–" { parts.append(current.teacher) }
            parts.append(current.timeRange)
            return parts.joined(separator: " · ")
        case .breakUntil(_, let next):
            guard let next else { return "Gleich geht es weiter." }
            return "Als Nächstes: \(next.subject)\(next.room.isEmpty ? "" : " – Raum \(next.room)") · \(next.timeRange)"
        case .beforeSchool(let next):
            var parts: [String] = []
            if !next.room.isEmpty { parts.append("Raum \(next.room)") }
            parts.append(next.timeRange)
            return parts.joined(separator: " · ")
        case .finished(_, let nextLesson), .noLessonsToday(_, let nextLesson), .noSchool(_, let nextLesson):
            guard let nextLesson else { return "Kein weiterer Unterricht eingetragen." }
            let day = nextLesson.start
            return "Nächster Unterricht: \(DateKit.format(day, choice: .longGerman)) · \(DateKit.time(nextLesson.startMinutes)) · \(nextLesson.subject)"
        }
    }

    var showsNextInline: Bool {
        if case .breakUntil = self { return true }
        if case .inLesson = self { return false }
        return true
    }
}

private extension WebUntisChangeKind {
    var menuTint: Color {
        switch self {
        case .cancelled: return .red
        case .roomChange: return .orange
        case .teacherChange: return .purple
        case .shift: return .yellow
        case .added: return .green
        case .exam: return .pink
        case .substitution, .other: return .blue
        }
    }
}
