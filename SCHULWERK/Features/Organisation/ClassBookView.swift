import SwiftUI
import AppKit

struct ClassBookEditorRequest: Identifiable {
    let id = UUID()
    var entry: ClassBookEntry
    var isNew: Bool
    var focusMissing: Bool = false
}

struct ClassBookMonthGroup: Identifiable {
    var month: Date
    var items: [ClassBookEntry]
    var id: Date { month }
}

struct ClassBookView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var search = ""
    @State private var subjectFilter: UUID?
    @State private var monthFilter: Date?
    @State private var editorRequest: ClassBookEditorRequest?
    @State private var deleteTarget: ClassBookEntry?
    @State private var showDeleteConfirm = false

    private var entries: [ClassBookEntry] {
        store.data.classBook.sorted { $0.date > $1.date }
    }

    private var filteredEntries: [ClassBookEntry] {
        var items = entries
        if let subjectFilter {
            items = items.filter { $0.subjectID == subjectFilter }
        }
        if let monthFilter {
            items = items.filter { DateKit.startOfMonth($0.date) == monthFilter }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            items = items.filter { entry in
                entry.topics.lowercased().contains(query)
                    || entry.exercises.lowercased().contains(query)
                    || entry.homework.lowercased().contains(query)
                    || entry.specialEvents.lowercased().contains(query)
                    || entry.missedContent.lowercased().contains(query)
                    || entry.lessonNumbers.lowercased().contains(query)
                    || store.subjectName(entry.subjectID).lowercased().contains(query)
            }
        }
        return items
    }

    private var groupedEntries: [ClassBookMonthGroup] {
        var order: [Date] = []
        var map: [Date: [ClassBookEntry]] = [:]
        for entry in filteredEntries {
            let month = DateKit.startOfMonth(entry.date)
            if map[month] == nil { order.append(month) }
            map[month, default: []].append(entry)
        }
        return order.map { ClassBookMonthGroup(month: $0, items: map[$0] ?? []) }
    }

    private var availableMonths: [Date] {
        var seen = Set<Date>()
        var result: [Date] = []
        for entry in entries {
            let month = DateKit.startOfMonth(entry.date)
            if seen.insert(month).inserted { result.append(month) }
        }
        return result
    }

    private var missingCount: Int {
        entries.filter { !$0.missedContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    private var coveredSubjects: Int {
        Set(entries.map(\.subjectID)).count
    }

    private var subtitle: String {
        guard !entries.isEmpty else { return "Chronologische Unterrichtsdokumentation" }
        let entryLabel = entries.count == 1 ? "Eintrag" : "Einträge"
        let subjectLabel = coveredSubjects == 1 ? "Fach" : "Fächer"
        return "\(entries.count) \(entryLabel) · \(coveredSubjects) \(subjectLabel)"
    }

    var body: some View {
        SWPage(title: "Klassenheft", subtitle: subtitle, symbol: "text.book.closed.fill", tint: .brown) {
            statsRow
            filterBar

            if entries.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "text.book.closed",
                        title: "Erster Eintrag fehlt",
                        message: "Dokumentiere Unterrichtsinhalte, Übungen und Hausaufgaben für jeden Berufsschultag – so entsteht eine vollständige Historie.",
                        actionTitle: "Eintrag anlegen",
                        action: { openNewEntry() }
                    )
                }
            } else if filteredEntries.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "line.3.horizontal.decrease.circle",
                        title: "Keine passenden Einträge",
                        message: "Passe Suche, Fach oder Monat an.",
                        actionTitle: "Filter zurücksetzen",
                        action: {
                            search = ""
                            subjectFilter = nil
                            monthFilter = nil
                        }
                    )
                }
            } else {
                timeline
            }
        }
        .sheet(item: $editorRequest) { request in
            ClassBookEntryEditor(
                request: request,
                subjects: store.sortedSubjects,
                teachers: store.sortedTeachers,
                accent: store.accentColor,
                onDelete: { id in
                    store.delete(id: id, from: \.classBook)
                    app.showToast("Eintrag gelöscht", symbol: "trash")
                },
                onSave: { entry in
                    store.upsert(entry, in: \.classBook)
                    if request.isNew {
                        store.log("Klassenheft-Eintrag angelegt", symbol: "text.book.closed.fill")
                    }
                    app.showToast(request.isNew ? "Eintrag angelegt" : "Eintrag gespeichert")
                }
            )
        }
        .confirmationDialog("Eintrag löschen?", isPresented: $showDeleteConfirm) {
            Button("Löschen", role: .destructive) {
                if let target = deleteTarget {
                    store.delete(id: target.id, from: \.classBook)
                    app.showToast("Eintrag gelöscht", symbol: "trash")
                }
                deleteTarget = nil
            }
            Button("Abbrechen", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Der Eintrag vom \(deleteTarget.map { DateKit.format($0.date, choice: .ddMMyyyy) } ?? "") wird dauerhaft entfernt.")
        }
    }

    // MARK: Kopfbereich

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Einträge",
                value: "\(entries.count)",
                note: "dokumentierte Stunden",
                symbol: "text.book.closed",
                tint: .brown
            )
            SWStatTile(
                label: "Fächer",
                value: "\(coveredSubjects)",
                note: "abgedeckt",
                symbol: "book.closed",
                tint: .teal
            )
            SWStatTile(
                label: "Letzter Eintrag",
                value: entries.first.map { DateKit.format($0.date, choice: .ddMMyy) } ?? "–",
                note: entries.first.map { DateKit.weekdayName(DateKit.weekdayNumber($0.date)) } ?? "noch keiner",
                symbol: "clock.arrow.circlepath",
                tint: .blue
            )
            SWStatTile(
                label: "Lücken",
                value: "\(missingCount)",
                note: "fehlende Inhalte",
                symbol: "exclamationmark.triangle",
                tint: missingCount > 0 ? .orange : .green
            )
        }
    }

    private var filterBar: some View {
        HStack(spacing: SWSpacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Themen, Übungen, Hausaufgaben durchsuchen", text: $search)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
                if !search.isEmpty {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            .frame(maxWidth: 360)

            Picker("", selection: $subjectFilter) {
                Text("Alle Fächer").tag(UUID?.none)
                ForEach(store.sortedSubjects) { subject in
                    Text(subject.name).tag(UUID?.some(subject.id))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 170)

            Picker("", selection: $monthFilter) {
                Text("Alle Monate").tag(Date?.none)
                ForEach(availableMonths, id: \.self) { month in
                    Text(DateKit.monthName(month)).tag(Date?.some(month))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 150)

            Spacer()

            Button {
                openNewEntry(focusMissing: true)
            } label: {
                Label("Lücke nachtragen", systemImage: "exclamationmark.bubble")
            }
            .buttonStyle(SWSecondaryButtonStyle())

            Button {
                openNewEntry()
            } label: {
                Label("Eintrag", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            .disabled(store.sortedSubjects.isEmpty)
            .help(store.sortedSubjects.isEmpty ? "Lege zuerst ein Fach an." : "Neuen Klassenheft-Eintrag anlegen")
        }
    }

    // MARK: Zeitleiste

    private var timeline: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            ForEach(groupedEntries) { group in
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(DateKit.monthName(group.month))
                            .font(SWFont.sectionTitle)
                        Text("\(group.items.count)")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Text(group.items.count == 1 ? "1 Eintrag" : "\(group.items.count) Einträge")
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 2)

                    VStack(spacing: SWSpacing.sm) {
                        ForEach(group.items) { entry in
                            entryCard(entry)
                        }
                    }
                }
            }
        }
    }

    private func entryCard(_ entry: ClassBookEntry) -> some View {
        let subject = store.subject(entry.subjectID)
        let color = store.subjectColor(entry.subjectID)
        return HStack(alignment: .top, spacing: SWSpacing.md) {
            VStack(spacing: 1) {
                Text("\(DateKit.calendar.component(.day, from: entry.date))")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
                Text(DateKit.weekdayShort(DateKit.weekdayNumber(entry.date)))
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                Text(DateKit.monthNameShort(entry.date))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .frame(width: 46, height: 56)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: SWSpacing.xs) {
                    Circle().fill(color).frame(width: 7, height: 7)
                    Text(subject?.name ?? store.subjectName(entry.subjectID))
                        .font(SWFont.bodyStrong)
                    SWBadge(text: "\(entry.lessonNumbers). Std.", tint: color)
                    if !entry.missedContent.isEmpty {
                        SWBadge(text: "Lücke", tint: .orange, symbol: "exclamationmark.triangle.fill")
                    }
                    Spacer()
                    if let teacher = entry.teacherID {
                        Text(store.teacherName(teacher))
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                    Menu {
                        Button("Bearbeiten …") { openEdit(entry) }
                        Button("Klassenheft-Eintrag duplizieren") { duplicate(entry) }
                        if let subject {
                            Divider()
                            Button("Fach „\(subject.name)“ öffnen") {
                                app.selectedSubjectID = subject.id
                                app.section = .subjects
                            }
                        }
                        Divider()
                        Button("Löschen", role: .destructive) {
                            deleteTarget = entry
                            showDeleteConfirm = true
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 22, height: 22)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }

                if !entry.topics.isEmpty {
                    Text(entry.topics)
                        .font(SWFont.body)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !entry.exercises.isEmpty {
                    detailRow(icon: "hammer", label: "Übungen", text: entry.exercises, tint: .blue)
                }
                if !entry.homework.isEmpty {
                    detailRow(icon: "pencil.and.list.clipboard", label: "Hausaufgaben", text: entry.homework, tint: .teal)
                }
                if !entry.specialEvents.isEmpty {
                    detailRow(icon: "star", label: "Besonderes", text: entry.specialEvents, tint: .purple)
                }
                if !entry.missedContent.isEmpty {
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                            .padding(.top, 2)
                        Text(entry.missedContent)
                            .font(SWFont.secondary)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                }

                if entry.topics.isEmpty && entry.exercises.isEmpty && entry.homework.isEmpty && entry.specialEvents.isEmpty && entry.missedContent.isEmpty {
                    Text("Keine Inhalte dokumentiert")
                        .font(SWFont.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(SWSpacing.md)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
        .contentShape(Rectangle())
        .onTapGesture { openEdit(entry) }
        .contextMenu {
            Button("Bearbeiten …") { openEdit(entry) }
            Button("Duplizieren") { duplicate(entry) }
            Button("Löschen", role: .destructive) {
                deleteTarget = entry
                showDeleteConfirm = true
            }
        }
    }

    private func detailRow(icon: String, label: String, text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 12)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Text(text)
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Aktionen

    private func openNewEntry(focusMissing: Bool = false) {
        guard let firstSubject = store.sortedSubjects.first else {
            app.showToast("Bitte zuerst ein Fach anlegen", symbol: "exclamationmark.triangle")
            return
        }
        var entry = ClassBookEntry(date: Date(), subjectID: firstSubject.id)
        entry.lessonNumbers = "1–2"
        entry.teacherID = firstSubject.teacherID
        editorRequest = ClassBookEditorRequest(entry: entry, isNew: true, focusMissing: focusMissing)
    }

    private func openEdit(_ entry: ClassBookEntry) {
        editorRequest = ClassBookEditorRequest(entry: entry, isNew: false)
    }

    private func duplicate(_ entry: ClassBookEntry) {
        var copy = entry
        copy.id = UUID()
        copy.date = DateKit.startOfDay(Date())
        store.upsert(copy, in: \.classBook)
        store.log("Klassenheft-Eintrag dupliziert", symbol: "doc.on.doc")
        app.showToast("Eintrag dupliziert", symbol: "doc.on.doc")
    }
}

// MARK: - Editor

struct ClassBookEntryEditor: View {
    @Environment(\.dismiss) private var dismiss

    let request: ClassBookEditorRequest
    let subjects: [Subject]
    let teachers: [Teacher]
    var accent: Color
    var onDelete: (UUID) -> Void
    var onSave: (ClassBookEntry) -> Void

    @State private var draft: ClassBookEntry
    @State private var showDelete = false

    init(request: ClassBookEditorRequest, subjects: [Subject], teachers: [Teacher], accent: Color, onDelete: @escaping (UUID) -> Void, onSave: @escaping (ClassBookEntry) -> Void) {
        self.request = request
        self.subjects = subjects
        self.teachers = teachers
        self.accent = accent
        self.onDelete = onDelete
        self.onSave = onSave
        _draft = State(initialValue: request.entry)
    }

    private var subject: Subject? {
        subjects.first { $0.id == draft.subjectID }
    }

    private var hasContent: Bool {
        [draft.topics, draft.exercises, draft.homework, draft.specialEvents, draft.missedContent]
            .contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(request.isNew ? "Neuer Klassenheft-Eintrag" : "Eintrag bearbeiten", systemImage: "text.book.closed.fill")
                    .font(SWFont.sectionTitle)
                Spacer()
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
            .padding(SWSpacing.lg)

            Divider().opacity(0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    if request.focusMissing {
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: "exclamationmark.bubble")
                                .foregroundStyle(.orange)
                            Text("Trage hier nach, welche Inhalte dir fehlen. Der Eintrag bleibt in der Historie sichtbar markiert.")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(SWSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                    }

                    HStack(spacing: SWSpacing.md) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Datum").font(SWFont.caption).foregroundStyle(.secondary)
                            DatePicker("", selection: $draft.date, displayedComponents: .date)
                                .labelsHidden()
                                .datePickerStyle(.field)
                        }
                        NotesTextField(label: "Stunden", text: $draft.lessonNumbers, placeholder: "1–2", width: 48)
                            .frame(maxWidth: 150)
                        Spacer()
                    }

                    HStack(spacing: SWSpacing.md) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Fach").font(SWFont.caption).foregroundStyle(.secondary)
                            Picker("", selection: $draft.subjectID) {
                                ForEach(subjects) { item in
                                    Text(item.name).tag(item.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 210)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Lehrkraft").font(SWFont.caption).foregroundStyle(.secondary)
                            Picker("", selection: $draft.teacherID) {
                                Text("Keine Angabe").tag(UUID?.none)
                                ForEach(teachers) { teacher in
                                    Text(teacher.name).tag(UUID?.some(teacher.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 190)
                        }
                        Spacer()
                        if let subject {
                            HStack(spacing: 4) {
                                Circle().fill(storeColor(subject.colorHex)).frame(width: 6, height: 6)
                                Text(subject.shortCode)
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    NotesMultilineField(
                        label: "Behandelte Themen",
                        text: $draft.topics,
                        placeholder: "z. B. Subnetting mit VLSM, Übungsaufgaben 4–6",
                        minHeight: 74
                    )

                    NotesMultilineField(
                        label: "Durchgeführte Übungen",
                        text: $draft.exercises,
                        placeholder: "z. B. Partnerarbeit am Aufgabenblatt 3",
                        minHeight: 60
                    )

                    NotesMultilineField(
                        label: "Hausaufgaben",
                        text: $draft.homework,
                        placeholder: "z. B. Aufgabenblatt 4 bis nächste Woche",
                        minHeight: 60
                    )

                    NotesMultilineField(
                        label: "Besondere Ereignisse",
                        text: $draft.specialEvents,
                        placeholder: "z. B. kurzfristige Vertretung, Exkursion",
                        minHeight: 54
                    )

                    NotesMultilineField(
                        label: "Fehlende Unterrichtsinhalte",
                        text: $draft.missedContent,
                        placeholder: "z. B. zweite Stunde gefehlt – VLAN-Grundlagen nacharbeiten",
                        minHeight: 64,
                        tint: .orange
                    )
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.5)

            HStack {
                if !request.isNew {
                    Button("Löschen", role: .destructive) { showDelete = true }
                        .buttonStyle(SWSecondaryButtonStyle())
                }
                Spacer()
                if !hasContent {
                    Text("Mindestens ein Inhaltsfeld ausfüllen")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button(request.isNew ? "Anlegen" : "Speichern") {
                    var saved = draft
                    saved.topics = saved.topics.trimmingCharacters(in: .whitespacesAndNewlines)
                    saved.exercises = saved.exercises.trimmingCharacters(in: .whitespacesAndNewlines)
                    saved.homework = saved.homework.trimmingCharacters(in: .whitespacesAndNewlines)
                    saved.specialEvents = saved.specialEvents.trimmingCharacters(in: .whitespacesAndNewlines)
                    saved.missedContent = saved.missedContent.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(saved)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: accent))
                .keyboardShortcut(.defaultAction)
                .disabled(!hasContent)
            }
            .padding(SWSpacing.md)
        }
        .frame(width: 760, height: 720)
        .background(Color.swCanvas)
        .confirmationDialog("Eintrag löschen?", isPresented: $showDelete) {
            Button("Löschen", role: .destructive) {
                onDelete(draft.id)
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Eintrag wird dauerhaft aus dem Klassenheft entfernt.")
        }
    }

    private func storeColor(_ hex: String) -> Color {
        Color(hex: hex)
    }
}
