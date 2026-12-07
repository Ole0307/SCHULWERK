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

struct MenuBarView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("SCHULWERK")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(store.data.student.displayName)
                        .font(SWFont.bodyStrong)
                }
                Spacer()
                SWRing(progress: store.trainingProgress, tint: store.accentColor, lineWidth: 4)
                    .frame(width: 30, height: 30)
            }

            Divider()

            VStack(alignment: .leading, spacing: 2) {
                Text("Nächster Berufsschultag")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                if let next = store.nextSchoolDay {
                    Text(DateKit.format(next, choice: .longGerman))
                        .font(SWFont.bodyStrong)
                    Text(daysLabel(for: next))
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    let lessons = store.lessons(on: next)
                    if !lessons.isEmpty {
                        Text("\(lessons.count) Stunden · ab \(DateKit.time(lessons[0].startMinutes)) · \(store.subjectName(lessons[0].subjectID))")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Keine Stunden eingetragen")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Keine Schultage konfiguriert")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !store.openAssignments.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Offene Aufgaben")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(store.openAssignments.count)")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.openAssignments.prefix(3)) { task in
                        HStack(spacing: 5) {
                            Image(systemName: task.isOverdue ? "exclamationmark.circle.fill" : "circle")
                                .font(.system(size: 9))
                                .foregroundStyle(task.isOverdue ? Color.red : Color.secondary)
                            Text(task.title)
                                .font(SWFont.caption)
                                .lineLimit(1)
                            Spacer()
                            if let due = task.dueDate {
                                Text(DateKit.relativeShort(due))
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: SWSpacing.xs) {
                Button {
                    openMain()
                } label: {
                    Label("Öffnen", systemImage: "macwindow")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Button {
                    openWindow(id: "quickEntry")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Neu", systemImage: "plus")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            }
        }
        .padding(SWSpacing.md)
        .frame(width: 320)
    }

    private func daysLabel(for date: Date) -> String {
        let days = DateKit.daysBetween(Date(), date)
        switch days {
        case 0: return "Heute"
        case 1: return "Morgen"
        default: return "in \(days) Tagen"
        }
    }

    private func openMain() {
        app.section = .dashboard
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
