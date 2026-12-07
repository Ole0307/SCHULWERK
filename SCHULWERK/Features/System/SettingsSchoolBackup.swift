import SwiftUI
import AppKit

// MARK: - Schule & Halbjahre

struct SettingsSchoolSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var termDraft: SettingsTermDraft?
    @State private var termToDelete: SchoolTerm?
    @State private var showActiveTermWarning = false

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Schulprofil", symbol: "building.columns.fill", tint: .indigo) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Schule") {
                        TextField("Berufsschule", text: $store.data.student.schoolName)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Klasse") {
                        TextField("z. B. FISI 12a", text: $store.data.student.className)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Bildungsgang") {
                        TextField("Fachinformatiker für Systemintegration", text: $store.data.student.program)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 260)
                    }
                }
            }

            SWCard("Berufsschultage", symbol: "calendar.day.timeline.left", tint: .teal) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("An welchen Wochentagen findet Berufsschule statt?")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.xs) {
                        ForEach(1...7, id: \.self) { day in
                            weekdayButton(day)
                        }
                    }
                    Text("Aktuell: \(store.schoolDayLabel)")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    SettingsExplanation(
                        symbol: "beach.umbrella.fill",
                        text: "Ferien und Feiertage werden separat unter „Ferien & Feiertage“ verwaltet und bei der nächsten Schulstunde berücksichtigt."
                    )
                }
            }

            SWCard("Schulzeiten", symbol: "clock.fill", tint: .orange) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Unterrichtsbeginn", note: "Erste Stunde am Berufsschultag.") {
                        DatePicker("", selection: startTimeBinding, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .datePickerStyle(.stepperField)
                            .frame(width: 110)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Stundenlänge", note: "Dauer einer Unterrichtsstunde in Minuten.") {
                        Stepper("\(store.data.settings.lessonLengthMinutes) Min.",
                                value: $store.data.settings.lessonLengthMinutes,
                                in: 45...120,
                                step: 15)
                            .frame(width: 130)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Pause", note: "Pausenlänge zwischen Stunden.") {
                        Stepper("\(store.data.settings.breakMinutes) Min.",
                                value: $store.data.settings.breakMinutes,
                                in: 0...45,
                                step: 5)
                            .frame(width: 130)
                    }
                }
            }

            SWCard("Halbjahre", symbol: "calendar.badge.clock", tint: .purple) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    SettingsFieldRow("Aktives Halbjahr", note: "Filtert Stundenplan, Noten und Statistiken.") {
                        Picker("Aktives Halbjahr", selection: $store.data.settings.activeTermID) {
                            Text("Keines").tag(UUID?.none)
                            ForEach(store.sortedTerms) { term in
                                Text(term.name).tag(UUID?.some(term.id))
                            }
                        }
                        .labelsHidden()
                        .frame(width: 250)
                    }
                    Divider().opacity(0.5)

                    if store.sortedTerms.isEmpty {
                        SWEmptyState(
                            symbol: "calendar.badge.plus",
                            title: "Noch keine Halbjahre",
                            message: "Lege Berufsschulhalbjahre an, um Stundenplan und Noten zu ordnen.",
                            actionTitle: "Halbjahr anlegen",
                            action: { addTerm() }
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(store.sortedTerms) { term in
                                termRow(term)
                                if term.id != store.sortedTerms.last?.id {
                                    Divider().opacity(0.5)
                                }
                            }
                        }
                    }

                    HStack {
                        Button("Halbjahr hinzufügen") { addTerm() }
                            .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                        Text("\(store.sortedTerms.count) Halbjahre")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .sheet(item: $termDraft) { draft in
            SettingsTermEditor(draft: draft) { term in
                store.upsert(term, in: \.terms)
                if store.data.settings.activeTermID == nil {
                    store.data.settings.activeTermID = term.id
                }
                store.log("Halbjahr „\(term.name)“ gespeichert", symbol: "calendar")
                app.showToast("Halbjahr gespeichert")
            }
        }
        .confirmationDialog(
            "Halbjahr löschen?",
            isPresented: Binding(
                get: { termToDelete != nil },
                set: { if !$0 { termToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) { deleteSelectedTerm() }
            Button("Abbrechen", role: .cancel) { termToDelete = nil }
        } message: {
            Text("„\(termToDelete?.name ?? "Halbjahr")“ wird dauerhaft entfernt. Unterrichtsstunden bleiben erhalten, verlieren aber die Zuordnung.")
        }
        .alert("Aktives Halbjahr", isPresented: $showActiveTermWarning) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Das aktive Halbjahr kann nicht gelöscht werden. Wähle zuerst ein anderes Halbjahr aus.")
        }
    }

    private func weekdayButton(_ day: Int) -> some View {
        let selected = store.data.settings.schoolWeekdays.contains(day)
        let isLastSelected = selected && store.data.settings.schoolWeekdays.count <= 1
        return Button {
            var days = store.data.settings.schoolWeekdays
            if selected {
                days.removeAll { $0 == day }
            } else {
                days.append(day)
            }
            store.data.settings.schoolWeekdays = Array(Set(days)).sorted()
        } label: {
            VStack(spacing: 2) {
                Text(DateKit.weekdayShort(day))
                    .font(.system(size: 11, weight: .semibold))
                Text(String(day))
                    .font(.system(size: 8))
                    .opacity(0.6)
            }
            .frame(width: 42, height: 36)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? store.accentColor : Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Color.swStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLastSelected)
        .help(DateKit.weekdayName(day))
    }

    private var startTimeBinding: Binding<Date> {
        Binding(
            get: { DateKit.date(on: Date(), minutes: store.data.settings.schoolStartMinutes) },
            set: { newValue in
                store.data.settings.schoolStartMinutes = DateKit.minutesOfDay(newValue)
            }
        )
    }

    private func termRow(_ term: SchoolTerm) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: term.id == store.data.settings.activeTermID ? "largecircle.fill.circle" : "circle")
                .font(.system(size: 11))
                .foregroundStyle(term.id == store.data.settings.activeTermID ? store.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(term.name)
                    .font(SWFont.body)
                Text("\(DateKit.format(term.start, choice: store.data.settings.dateFormat)) – \(DateKit.format(term.end, choice: store.data.settings.dateFormat)) · \(term.dayCount) Tage")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if term.contains(Date()) {
                SWBadge(text: "Aktuell", tint: .green)
            }
            SWIconButton(symbol: "pencil", help: "Halbjahr bearbeiten") {
                termDraft = SettingsTermDraft(term: term)
            }
            SWIconButton(symbol: "trash", help: "Halbjahr löschen", tint: .red) {
                if term.id == store.data.settings.activeTermID {
                    showActiveTermWarning = true
                } else {
                    termToDelete = term
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func addTerm() {
        let calendar = DateKit.calendar
        let year = calendar.component(.year, from: Date())
        let month = calendar.component(.month, from: Date())
        let startYear = month >= 8 ? year : year - 1
        let start = store.activeTerm.map { DateKit.adding(days: 1, to: $0.end) }
            ?? calendar.date(from: DateComponents(year: startYear, month: 8, day: 1))
            ?? Date()
        termDraft = SettingsTermDraft(term: nil, name: "Neues Halbjahr", start: start, end: DateKit.adding(months: 6, to: start))
    }

    private func deleteSelectedTerm() {
        guard let term = termToDelete else { return }
        store.delete(id: term.id, from: \.terms)
        store.update { data in
            if data.settings.activeTermID == term.id {
                data.settings.activeTermID = data.terms.first?.id
            }
            for index in data.lessons.indices where data.lessons[index].termID == term.id {
                data.lessons[index].termID = nil
            }
        }
        store.log("Halbjahr „\(term.name)“ gelöscht", symbol: "trash")
        app.showToast("Halbjahr gelöscht", symbol: "trash")
        termToDelete = nil
    }
}

struct SettingsTermDraft: Identifiable {
    var id = UUID()
    var existingID: UUID?
    var name: String
    var start: Date
    var end: Date
    var note: String

    init(term: SchoolTerm?) {
        existingID = term?.id
        name = term?.name ?? "Neues Halbjahr"
        start = term?.start ?? Date()
        end = term?.end ?? DateKit.adding(months: 6, to: Date())
        note = term?.note ?? ""
    }

    init(term: SchoolTerm?, name: String, start: Date, end: Date) {
        existingID = term?.id
        self.name = name
        self.start = start
        self.end = end
        note = term?.note ?? ""
    }
}

private struct SettingsTermEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SchoolStore.self) private var store
    @State private var name: String
    @State private var start: Date
    @State private var end: Date
    @State private var note: String
    @State private var validationMessage: String?

    private let existingID: UUID?
    private let onSave: (SchoolTerm) -> Void

    init(draft: SettingsTermDraft, onSave: @escaping (SchoolTerm) -> Void) {
        _name = State(initialValue: draft.name)
        _start = State(initialValue: draft.start)
        _end = State(initialValue: draft.end)
        _note = State(initialValue: draft.note)
        existingID = draft.existingID
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Text(existingID == nil ? "Halbjahr anlegen" : "Halbjahr bearbeiten")
                    .font(SWFont.sectionTitle)
                Spacer()
                SWIconButton(symbol: "xmark", help: "Schließen") { dismiss() }
            }

            SWCard {
                VStack(spacing: SWSpacing.sm) {
                    HStack(spacing: SWSpacing.md) {
                        Text("Bezeichnung")
                            .font(SWFont.body)
                        Spacer()
                        TextField("z. B. 1. Halbjahr 2026/2027", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 280)
                    }
                    HStack(spacing: SWSpacing.md) {
                        Text("Beginn")
                            .font(SWFont.body)
                        Spacer()
                        DatePicker("", selection: $start, displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack(spacing: SWSpacing.md) {
                        Text("Ende")
                            .font(SWFont.body)
                        Spacer()
                        DatePicker("", selection: $end, in: start..., displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack(spacing: SWSpacing.md) {
                        Text("Notiz")
                            .font(SWFont.body)
                        Spacer()
                        TextField("Optional", text: $note)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 280)
                    }
                    HStack {
                        Text("\(DateKit.daysBetween(start, end) + 1) Kalendertage")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }

            if let validationMessage {
                Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 540)
        .background(Color.swCanvas)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            validationMessage = "Bitte eine Bezeichnung eingeben."
            return
        }
        guard end >= start else {
            validationMessage = "Das Ende muss nach dem Beginn liegen."
            return
        }
        var term = SchoolTerm(name: trimmed, start: DateKit.startOfDay(start), end: DateKit.startOfDay(end), note: note)
        if let existingID { term.id = existingID }
        onSave(term)
        dismiss()
    }
}

// MARK: - Sicherung

struct SettingsBackupSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var backups: [BackupInfo] = []
    @State private var backupToRestore: BackupInfo?
    @State private var backupToDelete: BackupInfo?
    @State private var errorMessage: String?

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Automatische Sicherungen", symbol: "clock.arrow.circlepath", tint: .green) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Automatisch sichern", note: "Beim Start, höchstens einmal pro Intervall.") {
                        Toggle("", isOn: $store.data.settings.autoBackupEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Intervall", note: "Abstand zwischen automatischen Sicherungen.") {
                        Stepper("\(store.data.settings.autoBackupIntervalDays) \(store.data.settings.autoBackupIntervalDays == 1 ? "Tag" : "Tage")",
                                value: $store.data.settings.autoBackupIntervalDays,
                                in: 1...30)
                            .frame(width: 140)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Aufbewahrung", note: "Ältere Sicherungen werden automatisch entfernt.") {
                        Stepper("\(store.data.settings.backupRetention) Sicherungen",
                                value: $store.data.settings.backupRetention,
                                in: 3...50)
                            .frame(width: 180)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Zuletzt gesichert", note: "Speicherort: \(store.backupsDirectory.lastPathComponent)") {
                        Text(lastBackupLabel)
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SWCard("Sicherungen", symbol: "externaldrive.fill", tint: .teal) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    HStack(spacing: SWSpacing.xs) {
                        Button("Sicherung erstellen") { createBackup() }
                            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                        Button("Ordner öffnen") {
                            store.ensureDirectories()
                            NSWorkspace.shared.activateFileViewerSelecting([store.backupsDirectory])
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                        if !backups.isEmpty {
                            Text("\(backups.count)")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Divider().opacity(0.5)

                    if backups.isEmpty {
                        SWEmptyState(
                            symbol: "externaldrive.badge.questionmark",
                            title: "Keine Sicherungen",
                            message: "Sicherungen schützen dich vor Datenverlust. Erstelle jetzt die erste Sicherung.",
                            actionTitle: "Sicherung erstellen",
                            action: { createBackup() }
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(backups) { backup in
                                backupRow(backup)
                                if backup.id != backups.last?.id {
                                    Divider().opacity(0.5)
                                }
                            }
                        }
                    }
                }
            }

            SettingsExplanation(
                symbol: "lock.shield.fill",
                text: "Sicherungen liegen als JSON-Dateien im lokalen App-Ordner. Vor jeder Wiederherstellung wird automatisch eine Sicherung des aktuellen Stands angelegt.",
                tint: .green
            )

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { reload() }
        .onChange(of: store.data.settings.backupRetention) { _, _ in
            store.purgeOldBackups()
            reload()
        }
        .confirmationDialog(
            "Sicherung wiederherstellen?",
            isPresented: Binding(
                get: { backupToRestore != nil },
                set: { if !$0 { backupToRestore = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Wiederherstellen", role: .destructive) { restoreSelected() }
            Button("Abbrechen", role: .cancel) { backupToRestore = nil }
        } message: {
            Text("Der aktuelle Datenstand wird vorher automatisch gesichert. Die Wiederherstellung ersetzt alle aktuellen Daten.")
        }
        .confirmationDialog(
            "Sicherung löschen?",
            isPresented: Binding(
                get: { backupToDelete != nil },
                set: { if !$0 { backupToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) { deleteSelected() }
            Button("Abbrechen", role: .cancel) { backupToDelete = nil }
        } message: {
            Text("Die Sicherungsdatei wird dauerhaft aus dem Sicherungsordner entfernt.")
        }
    }

    private var lastBackupLabel: String {
        guard let date = store.data.settings.lastBackupAt else { return "Noch nie" }
        return DateKit.format(date, choice: store.data.settings.dateFormat, withTime: true, use24h: store.data.settings.use24HourClock)
    }

    private func backupRow(_ backup: BackupInfo) -> some View {
        HStack(spacing: SWSpacing.sm) {
            Image(systemName: "doc.zipper")
                .font(.system(size: 12))
                .foregroundStyle(.green)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(DateKit.format(backup.date, choice: store.data.settings.dateFormat, withTime: true, use24h: store.data.settings.use24HourClock))
                    .font(SWFont.body)
                Text("\(backup.label) · \(formattedSize(backup.byteSize))")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Wiederherstellen") { backupToRestore = backup }
                .buttonStyle(SWSecondaryButtonStyle())
                .controlSize(.small)
            SWIconButton(symbol: "trash", help: "Sicherung löschen", tint: .red) {
                backupToDelete = backup
            }
        }
        .padding(.vertical, 5)
    }

    private func formattedSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func reload() {
        backups = store.backups()
    }

    private func createBackup() {
        if store.createBackup(label: "Manuell") != nil {
            store.saveImmediately()
            reload()
            app.showToast("Sicherung erstellt")
        } else {
            errorMessage = store.errorMessage ?? "Die Sicherung konnte nicht erstellt werden."
        }
    }

    private func restoreSelected() {
        guard let backup = backupToRestore else { return }
        do {
            try store.restore(from: backup.url)
            store.ensureDirectories()
            reload()
            app.showToast("Sicherung wiederhergestellt", symbol: "arrow.counterclockwise")
        } catch {
            errorMessage = error.localizedDescription
        }
        backupToRestore = nil
    }

    private func deleteSelected() {
        guard let backup = backupToDelete else { return }
        store.deleteBackup(backup)
        reload()
        app.showToast("Sicherung gelöscht", symbol: "trash")
        backupToDelete = nil
    }
}
