import SwiftUI

struct AttendanceView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selectedTermID: UUID?
    @State private var recordSheet: AttendanceRecordSheetContext?
    @State private var showQuickEntry = false
    @State private var selectedStatusFilter: AttendanceStatus?

    private var filteredRecords: [AttendanceRecord] {
        var records = store.data.attendance
        if let term = selectedTerm {
            records = records.filter { term.contains($0.date) }
        }
        if let selectedStatusFilter {
            records = records.filter { $0.status == selectedStatusFilter }
        }
        return records.sorted { $0.date > $1.date }
    }

    private var selectedTerm: SchoolTerm? {
        guard let selectedTermID else { return nil }
        return store.data.terms.first { $0.id == selectedTermID }
    }

    private var summary: AttendanceSummary {
        if let selectedTerm {
            return store.attendanceSummary(in: selectedTerm)
        }
        return store.attendanceSummary()
    }

    private var subjectBreakdown: [AttendanceSubjectBreakdown] {
        let records: [AttendanceRecord]
        if let selectedTerm {
            records = store.data.attendance.filter { selectedTerm.contains($0.date) }
        } else {
            records = store.data.attendance
        }
        let grouped = Dictionary(grouping: records) { $0.subjectID }
        return grouped.map { key, values in
            var summary = AttendanceSummary()
            for record in values {
                summary.addStatus(record.status)
            }
            return AttendanceSubjectBreakdown(
                subjectID: key,
                name: key == nil ? "Ohne Fach" : store.subjectName(key),
                color: store.subjectColor(key),
                summary: summary
            )
        }
        .sorted { lhs, rhs in
            if lhs.summary.relevant != rhs.summary.relevant { return lhs.summary.relevant > rhs.summary.relevant }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private var monthGroups: [AttendanceMonthGroup] {
        var groups: [AttendanceMonthGroup] = []
        for record in filteredRecords {
            let start = DateKit.startOfMonth(record.date)
            if let index = groups.firstIndex(where: { $0.month == start }) {
                groups[index].records.append(record)
            } else {
                groups.append(AttendanceMonthGroup(month: start, records: [record]))
            }
        }
        return groups.sorted { $0.month > $1.month }
    }

    private var todayLessons: [Lesson] { store.lessons(on: Date()) }

    var body: some View {
        SWPage(
            title: "Anwesenheit",
            subtitle: "Fehlzeiten, Verspätungen und Quote im Blick",
            symbol: "person.badge.clock.fill",
            tint: .cyan
        ) {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                headerActions
                kpiRow
                if !store.data.attendance.isEmpty {
                    breakdownCard
                }
                recordsSection
            }
        }
        .sheet(item: $recordSheet) { context in
            AttendanceRecordEditor(record: context.record, defaultDate: context.date)
                .environment(store)
                .environment(app)
        }
        .sheet(isPresented: $showQuickEntry) {
            AttendanceQuickSheet(date: Date())
                .environment(store)
                .environment(app)
        }
    }

    // MARK: - Kopf

    private var headerActions: some View {
        HStack(spacing: SWSpacing.sm) {
            Picker("", selection: $selectedTermID) {
                Text("Gesamtes Schuljahr").tag(UUID?.none)
                ForEach(store.sortedTerms) { term in
                    Text(term.name).tag(UUID?.some(term.id))
                }
            }
            .labelsHidden()
            .frame(width: 220)

            Spacer()

            if !todayLessons.isEmpty {
                Button {
                    markTodayPresent()
                } label: {
                    Label("Heute anwesend", systemImage: "checkmark.circle")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Button {
                    showQuickEntry = true
                } label: {
                    Label("Tag erfassen", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(SWSecondaryButtonStyle())
            }

            Button {
                recordSheet = AttendanceRecordSheetContext(record: nil, date: Date())
            } label: {
                Label("Eintrag", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    private var kpiRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWCard(padding: SWSpacing.sm) {
                HStack(spacing: SWSpacing.sm) {
                    SWRing(
                        progress: summary.quota,
                        tint: quotaColor(summary.quota),
                        lineWidth: 7,
                        label: "\(Int((summary.quota * 100).rounded()))%",
                        sublabel: "Quote"
                    )
                    .frame(width: 66, height: 66)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Anwesenheit")
                            .font(SWFont.bodyStrong)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("\(summary.present + summary.late) von \(summary.relevant) Einheiten")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.trailing, 2)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity)

            SWStatTile(label: "Entschuldigt", value: "\(summary.excused)", note: "Einheiten", symbol: "envelope.open.fill", tint: .orange)
            SWStatTile(label: "Unentschuldigt", value: "\(summary.unexcused)", note: "Einheiten", symbol: "xmark.circle.fill", tint: .red)
            SWStatTile(label: "Verspätet", value: "\(summary.late)", note: "Einheiten", symbol: "clock.badge.exclamationmark.fill", tint: .yellow)
            SWStatTile(label: "Ausfall / Frei", value: "\(summary.cancelled + summary.released)", note: "nicht gewertet", symbol: "minus.circle.fill", tint: .gray)
        }
    }

    private var breakdownCard: some View {
        SWCard("Fehlzeiten pro Fach") {
            let relevant = subjectBreakdown.filter { $0.summary.total > 0 }
            if relevant.isEmpty {
                SWEmptyState(symbol: "book.closed", title: "Keine Fächerzuordnung", message: "Weise deinen Anwesenheitseinträgen Fächer zu, um die Auswertung zu sehen.")
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: SWSpacing.sm) {
                        Text("Fach")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Anwesend")
                            .frame(width: 62, alignment: .trailing)
                        Text("Entsch.")
                            .frame(width: 54, alignment: .trailing)
                        Text("Unentsch.")
                            .frame(width: 62, alignment: .trailing)
                        Text("Quote")
                            .frame(width: 116, alignment: .trailing)
                    }
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)

                    ForEach(relevant) { entry in
                        HStack(spacing: SWSpacing.sm) {
                            HStack(spacing: 6) {
                                Circle().fill(entry.color).frame(width: 7, height: 7)
                                Text(entry.name)
                                    .font(SWFont.body)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text("\(entry.summary.present + entry.summary.late)")
                                .font(SWFont.number)
                                .frame(width: 62, alignment: .trailing)
                            Text("\(entry.summary.excused)")
                                .font(SWFont.number)
                                .foregroundStyle(entry.summary.excused > 0 ? Color.orange : Color.secondary)
                                .frame(width: 54, alignment: .trailing)
                            Text("\(entry.summary.unexcused)")
                                .font(SWFont.number)
                                .foregroundStyle(entry.summary.unexcused > 0 ? Color.red : Color.secondary)
                                .frame(width: 62, alignment: .trailing)

                            HStack(spacing: 6) {
                                SWProgressBar(value: entry.summary.quota, tint: quotaColor(entry.summary.quota), height: 4)
                                    .frame(width: 66)
                                Text("\(Int((entry.summary.quota * 100).rounded())) %")
                                    .font(SWFont.caption)
                                    .foregroundStyle(quotaColor(entry.summary.quota))
                                    .frame(width: 42, alignment: .trailing)
                            }
                            .frame(width: 116, alignment: .trailing)
                        }
                        .padding(.vertical, 5)
                        Divider().opacity(0.4)
                    }
                }
            }
        }
    }

    // MARK: - Einträge

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack(alignment: .center) {
                Text("Einträge")
                    .font(SWFont.sectionTitle)
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: SWSpacing.xs) {
                        SWFilterChip(title: "Alle", isSelected: selectedStatusFilter == nil, count: store.data.attendance.count) {
                            selectedStatusFilter = nil
                        }
                        ForEach(AttendanceStatus.allCases) { status in
                            SWFilterChip(
                                title: status.shortTitle,
                                isSelected: selectedStatusFilter == status,
                                count: store.data.attendance.filter { $0.status == status }.count
                            ) {
                                selectedStatusFilter = selectedStatusFilter == status ? nil : status
                            }
                        }
                    }
                }
                .frame(maxWidth: 560)
            }

            if filteredRecords.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "person.badge.clock",
                        title: "Keine Anwesenheitseinträge",
                        message: store.data.attendance.isEmpty
                            ? "Erfasse deinen ersten Tag und behalte Fehlzeiten sowie deine Quote im Blick."
                            : "Für diesen Filter gibt es keine Einträge.",
                        actionTitle: store.data.attendance.isEmpty ? "Tag erfassen" : nil
                    ) {
                        if todayLessons.isEmpty {
                            recordSheet = AttendanceRecordSheetContext(record: nil, date: Date())
                        } else {
                            showQuickEntry = true
                        }
                    }
                }
            } else {
                ForEach(monthGroups) { group in
                    VStack(alignment: .leading, spacing: SWSpacing.xxs) {
                        HStack(spacing: 5) {
                            Text(DateKit.monthName(group.month))
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            Text(group.records.count == 1 ? "· 1 Eintrag" : "· \(group.records.count) Einträge")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                            Spacer()
                        }
                        .padding(.top, 2)

                        ForEach(group.records) { record in
                            AttendanceRow(
                                record: record,
                                subjectName: record.subjectID == nil ? "Ohne Fach" : store.subjectName(record.subjectID),
                                subjectColor: store.subjectColor(record.subjectID)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                recordSheet = AttendanceRecordSheetContext(record: record, date: record.date)
                            }
                            .contextMenu {
                                Button("Bearbeiten") {
                                    recordSheet = AttendanceRecordSheetContext(record: record, date: record.date)
                                }
                                Button("Löschen", role: .destructive) {
                                    deleteRecord(record)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Aktionen

    private func markTodayPresent() {
        let existing = store.data.attendance.filter { DateKit.isSameDay($0.date, Date()) }
        var added = 0
        for lesson in todayLessons {
            let slot = lesson.timeRange
            if existing.contains(where: { $0.subjectID == lesson.subjectID && $0.lessonSlot == slot }) { continue }
            store.upsert(AttendanceRecord(
                date: DateKit.startOfDay(Date()),
                lessonSlot: slot,
                subjectID: lesson.subjectID,
                status: .present
            ), in: \.attendance)
            added += 1
        }
        if added > 0 {
            store.log("\(added) Unterrichtseinheiten als anwesend erfasst", symbol: "checkmark.circle")
            app.showToast("\(added) Einheiten erfasst")
        } else {
            app.showToast("Heute ist bereits alles erfasst", symbol: "info.circle")
        }
    }

    private func deleteRecord(_ record: AttendanceRecord) {
        store.delete(id: record.id, from: \.attendance)
        store.log("Anwesenheitseintrag gelöscht", symbol: "trash")
        app.showToast("Eintrag gelöscht")
    }

    private func quotaColor(_ quota: Double) -> Color {
        switch quota {
        case 0.9...: return .green
        case 0.75..<0.9: return .orange
        default: return .red
        }
    }
}

// MARK: - Hilfstypen

private struct AttendanceMonthGroup: Identifiable {
    var id: Date { month }
    let month: Date
    var records: [AttendanceRecord]
}

private struct AttendanceSubjectBreakdown: Identifiable {
    var id: String { subjectID?.uuidString ?? "ohne-fach" }
    let subjectID: UUID?
    let name: String
    let color: Color
    let summary: AttendanceSummary
}

private struct AttendanceRecordSheetContext: Identifiable {
    let id = UUID()
    let record: AttendanceRecord?
    let date: Date
}

private extension AttendanceSummary {
    mutating func addStatus(_ status: AttendanceStatus) {
        switch status {
        case .present: present += 1
        case .late: late += 1
        case .excused: excused += 1
        case .unexcused: unexcused += 1
        case .cancelled: cancelled += 1
        case .released: released += 1
        }
    }
}

private enum AttendanceStyle {
    static func tint(_ status: AttendanceStatus) -> Color {
        switch status {
        case .present: return .green
        case .excused: return .orange
        case .unexcused: return .red
        case .late: return .yellow
        case .cancelled: return .gray
        case .released: return .blue
        }
    }
}

private struct AttendanceRow: View {
    let record: AttendanceRecord
    let subjectName: String
    let subjectColor: Color

    var body: some View {
        HStack(spacing: SWSpacing.sm) {
            VStack(spacing: 0) {
                Text(DateKit.format(record.date, choice: .ddMMyy).split(separator: ".").first.map(String.init) ?? "")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text(DateKit.weekdayShort(DateKit.weekdayNumber(record.date)))
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 30)
            .padding(.vertical, 3)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))

            Circle()
                .fill(subjectColor)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1) {
                Text(subjectName)
                    .font(SWFont.body)
                    .lineLimit(1)
                Text(record.lessonSlot.isEmpty ? DateKit.format(record.date, choice: .longGerman) : "Stunde \(record.lessonSlot)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !record.note.isEmpty {
                Text(record.note)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .frame(maxWidth: 180, alignment: .trailing)
            }
            if record.isExternal {
                SWBadge(text: "WebUntis", tint: .indigo, symbol: "arrow.triangle.2.circlepath")
            }
            SWBadge(text: record.status.shortTitle, tint: AttendanceStyle.tint(record.status), symbol: record.status.symbol)
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, 5)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
    }
}

// MARK: - Eintrag bearbeiten

private struct AttendanceRecordEditor: View {
    let record: AttendanceRecord?
    let defaultDate: Date

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var lessonSlot = ""
    @State private var subjectID: UUID?
    @State private var status: AttendanceStatus = .present
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text(record == nil ? "Anwesenheit erfassen" : "Anwesenheit bearbeiten")
                .font(SWFont.sectionTitle)

            if record?.isExternal == true {
                Label("Dieser Eintrag stammt aus WebUntis. Beim Speichern wird er zu einem lokalen Eintrag und nicht mehr automatisch aktualisiert.", systemImage: "arrow.triangle.2.circlepath")
                    .font(SWFont.caption)
                    .foregroundStyle(.indigo)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: SWSpacing.md) {
                Text("Datum")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden()
            }

            HStack(spacing: SWSpacing.md) {
                Text("Unterricht")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                TextField("z. B. 1–2", text: $lessonSlot)
                    .textFieldStyle(.plain)
                    .frame(maxWidth: 160)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                Spacer()
            }

            HStack(spacing: SWSpacing.md) {
                Text("Fach")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                Picker("", selection: $subjectID) {
                    Text("Ohne Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Status")
                    .font(SWFont.body)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: SWSpacing.xs)], alignment: .leading, spacing: SWSpacing.xs) {
                    ForEach(AttendanceStatus.allCases) { option in
                        Button {
                            status = option
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: option.symbol)
                                    .font(.system(size: 10))
                                Text(option.title)
                                    .font(SWFont.caption)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .foregroundStyle(status == option ? Color.white : AttendanceStyle.tint(option))
                            .background(status == option ? AttendanceStyle.tint(option) : Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: SWSpacing.md) {
                Text("Notiz")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                TextField("Optional", text: $note, axis: .vertical)
                    .lineLimit(2...3)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            }

            HStack {
                if record != nil {
                    Button("Löschen", role: .destructive) {
                        if let record {
                            store.delete(id: record.id, from: \.attendance)
                            store.log("Anwesenheitseintrag gelöscht", symbol: "trash")
                            app.showToast("Eintrag gelöscht")
                        }
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .font(SWFont.body)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, SWSpacing.xs)
        }
        .padding(SWSpacing.lg)
        .frame(width: 500)
        .background(Color.swCanvas)
        .onAppear {
            if let record {
                date = record.date
                lessonSlot = record.lessonSlot
                subjectID = record.subjectID
                status = record.status
                note = record.note
            } else {
                date = defaultDate
                subjectID = store.lessons(on: defaultDate).first?.subjectID
            }
        }
    }

    private func save() {
        var result = record ?? AttendanceRecord(date: date)
        result.date = DateKit.startOfDay(date)
        result.lessonSlot = lessonSlot.trimmingCharacters(in: .whitespaces)
        result.subjectID = subjectID
        result.status = status
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if record?.isExternal == true {
            result.origin = .manual
            result.externalID = nil
            result.lastSyncedAt = nil
        }
        store.upsert(result, in: \.attendance)
        store.log("Anwesenheit: \(status.title) erfasst", symbol: status.symbol)
        app.showToast("Eintrag gespeichert")
        dismiss()
    }
}

// MARK: - Tageserfassung

private struct AttendanceQuickSheet: View {
    let date: Date

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var selectedDate = Date()
    @State private var statuses: [UUID: AttendanceStatus] = [:]
    @State private var onlyDeviations = false

    private var lessons: [Lesson] { store.lessons(on: selectedDate) }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tag erfassen")
                        .font(SWFont.sectionTitle)
                    Text("Status pro Unterrichtseinheit festlegen")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                DatePicker("", selection: $selectedDate, displayedComponents: .date)
                    .labelsHidden()
            }

            if lessons.isEmpty {
                SWEmptyState(
                    symbol: "calendar.badge.minus",
                    title: "Kein Unterricht",
                    message: store.holidayName(on: selectedDate) ?? "An diesem Tag ist kein Unterricht eingetragen."
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: SWSpacing.xxs) {
                        ForEach(lessons) { lesson in
                            HStack(spacing: SWSpacing.sm) {
                                Circle()
                                    .fill(store.subjectColor(lesson.subjectID))
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(store.subjectName(lesson.subjectID))
                                        .font(SWFont.body)
                                    Text(lesson.timeRange)
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Picker("", selection: Binding(
                                    get: { statuses[lesson.id] ?? .present },
                                    set: { statuses[lesson.id] = $0 }
                                )) {
                                    ForEach(AttendanceStatus.allCases) { status in
                                        Text(status.title).tag(status)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 150)
                            }
                            .padding(.horizontal, SWSpacing.sm)
                            .padding(.vertical, 5)
                            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
                        }
                    }
                }
                .frame(maxHeight: 300)
            }

            Toggle("Nur Abweichungen speichern", isOn: $onlyDeviations)
                .toggleStyle(.checkbox)
                .font(SWFont.body)

            HStack {
                Button("Alle anwesend") {
                    var map: [UUID: AttendanceStatus] = [:]
                    for lesson in lessons { map[lesson.id] = .present }
                    statuses = map
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Spacer()

                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(lessons.isEmpty)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 560)
        .frame(minHeight: 420)
        .background(Color.swCanvas)
        .onAppear {
            selectedDate = date
            var map: [UUID: AttendanceStatus] = [:]
            for lesson in lessons { map[lesson.id] = .present }
            statuses = map
        }
    }

    private func save() {
        var saved = 0
        for lesson in lessons {
            let status = statuses[lesson.id] ?? .present
            if onlyDeviations && status == .present { continue }
            let slot = lesson.timeRange
            let day = DateKit.startOfDay(selectedDate)
            if var existing = store.data.attendance.first(where: {
                DateKit.isSameDay($0.date, day) && $0.subjectID == lesson.subjectID && $0.lessonSlot == slot
            }) {
                existing.status = status
                store.upsert(existing, in: \.attendance)
            } else {
                store.upsert(AttendanceRecord(
                    date: day,
                    lessonSlot: slot,
                    subjectID: lesson.subjectID,
                    status: status
                ), in: \.attendance)
            }
            saved += 1
        }
        if saved > 0 {
            store.log("\(saved) Anwesenheitseinträge erfasst", symbol: "person.badge.clock")
            app.showToast("\(saved) Einträge gespeichert")
        } else {
            app.showToast("Keine Abweichungen zu speichern", symbol: "info.circle")
        }
        dismiss()
    }
}
