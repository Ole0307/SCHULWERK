import SwiftUI

struct ExamsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var filter: ExamFilter = .upcoming
    @State private var subjectFilter: UUID?
    @State private var query = ""
    @State private var showNewExam = false
    @State private var editingExam: Exam?
    @State private var resultExam: Exam?
    @State private var deletingExam: Exam?
    @State private var highlightedID: UUID?

    private var filteredExams: [Exam] {
        var exams = store.data.exams
        switch filter {
        case .upcoming:
            exams = exams.filter { $0.date >= DateKit.startOfDay(Date()) }
        case .past:
            exams = exams.filter { $0.date < DateKit.startOfDay(Date()) }
        case .all:
            break
        }
        if let subjectFilter {
            exams = exams.filter { $0.subjectID == subjectFilter }
        }
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            exams = exams.filter {
                $0.title.localizedCaseInsensitiveContains(trimmed) ||
                $0.topics.localizedCaseInsensitiveContains(trimmed) ||
                $0.preparation.localizedCaseInsensitiveContains(trimmed) ||
                store.subjectName($0.subjectID).localizedCaseInsensitiveContains(trimmed)
            }
        }
        switch filter {
        case .past, .all:
            return exams.sorted { $0.date > $1.date }
        case .upcoming:
            return exams.sorted { $0.date < $1.date }
        }
    }

    private var upcomingExams: [Exam] {
        store.upcomingExams
    }

    private var examsWithResults: [Exam] {
        store.data.exams.filter { $0.resultGrade != nil }
    }

    private var averageResult: Double? {
        GradingEngine.average(examsWithResults.compactMap { exam in
            exam.resultGrade.map { Grade(subjectID: exam.subjectID, title: exam.title, value: $0, weight: exam.weight) }
        }, weighted: false)
    }

    private var nextExam: Exam? {
        upcomingExams.first
    }

    var body: some View {
        SWPage(
            title: "Prüfungen",
            subtitle: "Klassenarbeiten, Prüfungen und Ergebnisse planen",
            symbol: "doc.text.magnifyingglass",
            tint: .pink
        ) {
            if store.sortedSubjects.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "book.closed",
                        title: "Noch keine Fächer",
                        message: "Prüfungen lassen sich erst anlegen, wenn mindestens ein Fach existiert.",
                        actionTitle: "Fächer verwalten",
                        action: { app.section = .subjects }
                    )
                }
            } else {
                kpiRow
                toolbar
                examList
            }
        }
        .sheet(isPresented: $showNewExam) {
            ExamEditorSheet(existing: nil, initialSubjectID: subjectFilter ?? store.sortedSubjects.first?.id)
                .environment(store)
                .environment(app)
        }
        .sheet(item: $editingExam) { exam in
            ExamEditorSheet(existing: exam, initialSubjectID: exam.subjectID)
                .environment(store)
                .environment(app)
        }
        .sheet(item: $resultExam) { exam in
            ExamResultSheet(exam: exam)
                .environment(store)
                .environment(app)
        }
        .confirmationDialog(
            "Prüfung löschen?",
            isPresented: Binding(get: { deletingExam != nil }, set: { if !$0 { deletingExam = nil } }),
            titleVisibility: .visible,
            presenting: deletingExam
        ) { exam in
            Button("Prüfung und verknüpfte Note löschen", role: .destructive) {
                remove(exam, includingGrade: true)
            }
            Button("Nur Prüfung löschen", role: .destructive) {
                remove(exam, includingGrade: false)
            }
            Button("Abbrechen", role: .cancel) { deletingExam = nil }
        } message: { exam in
            Text("„\(exam.title)“ wird entfernt. Eine eventuell verknüpfte Note kann ebenfalls gelöscht werden.")
        }
        .onAppear {
            if let selected = app.selectedExamID {
                highlightedID = selected
                filter = .all
                app.selectedExamID = nil
            }
        }
    }

    // MARK: - Kennzahlen

    private var kpiRow: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: SWSpacing.sm)], spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Nächste Prüfung",
                value: nextExam.map { countdownShort($0) } ?? "–",
                note: nextExam.map { "\($0.title) · \(store.subjectCode($0.subjectID))" } ?? "Keine anstehend",
                symbol: "calendar.badge.clock",
                tint: .pink
            )
            SWStatTile(
                label: "Anstehend",
                value: "\(upcomingExams.count)",
                note: upcomingExams.isEmpty ? "Alles erledigt" : "Prüfungen geplant",
                symbol: "doc.text.fill",
                tint: .orange
            )
            SWStatTile(
                label: "Ergebnis-Schnitt",
                value: averageResult.map(GradingEngine.germanString) ?? "–",
                note: examsWithResults.isEmpty ? "Noch keine Ergebnisse" : "\(examsWithResults.count) Ergebnisse",
                symbol: "chart.bar.fill",
                tint: .purple
            )
            SWStatTile(
                label: "Offene Ergebnisse",
                value: "\(store.openGradeCount)",
                note: store.openGradeCount == 0 ? "Alles eingetragen" : "Vergangene ohne Note",
                symbol: "exclamationmark.circle",
                tint: store.openGradeCount > 0 ? .red : .green
            )
        }
    }

    // MARK: - Filterleiste

    private var toolbar: some View {
        HStack(spacing: SWSpacing.sm) {
            HStack(spacing: SWSpacing.xs) {
                ForEach(ExamFilter.allCases) { item in
                    SWFilterChip(
                        title: item.title,
                        isSelected: filter == item,
                        count: item == .upcoming ? upcomingExams.count : (item == .past ? store.pastExams.count : nil)
                    ) {
                        filter = item
                    }
                }
            }

            Menu {
                Button("Alle Fächer") { subjectFilter = nil }
                Divider()
                ForEach(store.sortedSubjects) { subject in
                    Button(subject.name) { subjectFilter = subject.id }
                }
            } label: {
                Label(subjectFilter == nil ? "Alle Fächer" : store.subjectName(subjectFilter), systemImage: "book.closed")
                    .font(SWFont.secondary)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 150)

            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                TextField("Suchen", text: $query)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            .frame(width: 160)

            Spacer()

            Button {
                showNewExam = true
            } label: {
                Label("Prüfung anlegen", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    // MARK: - Liste

    @ViewBuilder
    private var examList: some View {
        if filteredExams.isEmpty {
            SWCard {
                SWEmptyState(
                    symbol: filter == .past ? "checkmark.seal" : "doc.text.magnifyingglass",
                    title: emptyTitle,
                    message: emptyMessage,
                    actionTitle: filter == .upcoming ? "Prüfung anlegen" : nil,
                    action: filter == .upcoming ? { showNewExam = true } : nil
                )
            }
        } else if filter == .all {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                if !upcomingFilteredExams.isEmpty {
                    VStack(alignment: .leading, spacing: SWSpacing.sm) {
                        SWSectionTitle(title: "Anstehende Prüfungen", subtitle: "\(upcomingFilteredExams.count) Einträge")
                        ForEach(upcomingFilteredExams) { exam in
                            examCard(exam)
                        }
                    }
                }
                if !pastFilteredExams.isEmpty {
                    VStack(alignment: .leading, spacing: SWSpacing.sm) {
                        SWSectionTitle(title: "Vergangene Prüfungen", subtitle: "\(pastFilteredExams.count) Einträge")
                        ForEach(pastFilteredExams) { exam in
                            examCard(exam)
                        }
                    }
                    .padding(.top, SWSpacing.xs)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                SWSectionTitle(
                    title: filter == .past ? "Vergangene Prüfungen" : "Anstehende Prüfungen",
                    subtitle: "\(filteredExams.count) Einträge"
                )
                ForEach(filteredExams) { exam in
                    examCard(exam)
                }
            }
        }
    }

    private var upcomingFilteredExams: [Exam] {
        filteredExams
            .filter { $0.date >= DateKit.startOfDay(Date()) }
            .sorted { $0.date < $1.date }
    }

    private var pastFilteredExams: [Exam] {
        filteredExams
            .filter { $0.date < DateKit.startOfDay(Date()) }
            .sorted { $0.date > $1.date }
    }

    private var emptyTitle: String {
        if !query.isEmpty { return "Keine Treffer" }
        return filter == .past ? "Noch keine vergangenen Prüfungen" : "Keine anstehenden Prüfungen"
    }

    private var emptyMessage: String {
        if !query.isEmpty { return "Für die aktuelle Suche wurden keine Prüfungen gefunden." }
        return filter == .past
            ? "Sobald eine Prüfung vorbei ist, erscheint sie hier."
            : "Plane deine nächste Klassenarbeit oder Prüfung mit Datum, Lernstoff und Erinnerung."
    }

    private func examCard(_ exam: Exam) -> some View {
        let isUpcoming = exam.date >= DateKit.startOfDay(Date())
        let subject = store.subject(exam.subjectID)
        let linkedGrade = linkedGrade(for: exam)
        let isHighlighted = highlightedID == exam.id
        return HStack(alignment: .top, spacing: SWSpacing.md) {
            dateBlock(exam.date, tint: subject.map { Color(hex: $0.colorHex) } ?? .pink)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: SWSpacing.xs) {
                    Text(exam.title)
                        .font(SWFont.bodyStrong)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    SWBadge(text: exam.kind.title, tint: subject.map { Color(hex: $0.colorHex) } ?? .pink)
                    if exam.isExternal {
                        SWBadge(text: "WebUntis", tint: .indigo, symbol: "arrow.triangle.2.circlepath")
                    }
                    if !isUpcoming, linkedGrade == nil {
                        SWBadge(text: "Ergebnis fehlt", tint: .orange, symbol: "exclamationmark")
                    }
                    if exam.reminderEnabled && isUpcoming {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.tertiary)
                            .help("Erinnerung aktiv")
                    }
                    Spacer(minLength: 0)
                    if isUpcoming {
                        Text(countdownLong(exam))
                            .font(SWFont.tiny)
                            .foregroundStyle(daysColor(exam))
                    }
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(subject.map { Color(hex: $0.colorHex) } ?? .gray)
                        .frame(width: 6, height: 6)
                    Text(subject?.name ?? "Ohne Fach")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(DateKit.format(exam.date, choice: store.data.settings.dateFormat))
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    if exam.weight != 1 {
                        Text("· Gewichtung \(weightString(exam.weight))")
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    if !exam.room.isEmpty {
                        Text("· Raum \(exam.room)")
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    if !exam.className.isEmpty {
                        Text("· \(exam.className)")
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    if let start = exam.startMinutes {
                        Text("· \(DateKit.time(start))" + (exam.endMinutes.map { "–\(DateKit.time($0))" } ?? ""))
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                if !exam.topics.isEmpty {
                    Text("Lernstoff: \(exam.topics)")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if !exam.preparation.isEmpty {
                    Text("Vorbereitung: \(exam.preparation)")
                        .font(SWFont.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: SWSpacing.xs)

            VStack(alignment: .trailing, spacing: SWSpacing.xs) {
                if let linkedGrade {
                    HStack(spacing: 5) {
                        Text("Ergebnis")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                        SWGradeBadge(grade: linkedGrade.value, system: store.gradeSystem, size: 30)
                    }
                } else if isUpcoming {
                    Button("Lernplan") {
                        app.selectedExamID = exam.id
                        app.section = .studyPlanner
                        app.showToast("Lernplaner für „\(exam.title)“", symbol: "calendar.badge.clock")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                }

                HStack(spacing: 2) {
                    SWIconButton(
                        symbol: linkedGrade == nil ? "checkmark.circle" : "pencil.circle",
                        help: isUpcoming ? "Ergebnis eintragen" : "Ergebnis bearbeiten",
                        tint: .green
                    ) {
                        resultExam = exam
                    }
                    SWIconButton(symbol: "pencil", help: "Prüfung bearbeiten") {
                        editingExam = exam
                    }
                    SWIconButton(symbol: "trash", help: "Prüfung löschen", tint: .red.opacity(0.8)) {
                        deletingExam = exam
                    }
                }
            }
        }
        .padding(SWSpacing.md)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(isHighlighted ? store.accentColor.opacity(0.7) : Color.swStroke, lineWidth: isHighlighted ? 1.5 : 1)
        )
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
        .contextMenu {
            Button("Ergebnis eintragen …") { resultExam = exam }
            Button("Bearbeiten …") { editingExam = exam }
            Button("Lernplan im Lernplaner anlegen") {
                app.selectedExamID = exam.id
                app.section = .studyPlanner
            }
            Divider()
            Button("Löschen", role: .destructive) { deletingExam = exam }
        }
    }

    private func dateBlock(_ date: Date, tint: Color) -> some View {
        VStack(spacing: 0) {
            Text("\(DateKit.calendar.component(.day, from: date))")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(DateKit.monthNameShort(date).uppercased())
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .frame(width: 46, height: 48)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    // MARK: - Helfer

    private func linkedGrade(for exam: Exam) -> Grade? {
        store.data.grades.first { $0.examID == exam.id }
    }

    private func remove(_ exam: Exam, includingGrade: Bool) {
        if includingGrade {
            let grades = store.data.grades.filter { $0.examID == exam.id }
            store.delete(id: exam.id, from: \.exams)
            for grade in grades {
                store.delete(id: grade.id, from: \.grades)
            }
        } else {
            store.delete(id: exam.id, from: \.exams)
            store.update { data in
                for index in data.grades.indices where data.grades[index].examID == exam.id {
                    data.grades[index].examID = nil
                }
            }
        }
        store.log("Prüfung „\(exam.title)“ gelöscht", symbol: "trash")
        app.showToast("Prüfung gelöscht", symbol: "trash")
        deletingExam = nil
        NotificationCenterService.shared.reschedule(store: store)
    }

    private func countdownShort(_ exam: Exam) -> String {
        let days = exam.daysUntil
        if days <= 0 { return "Heute" }
        if days == 1 { return "Morgen" }
        return "in \(days) Tagen"
    }

    private func countdownLong(_ exam: Exam) -> String {
        let days = exam.daysUntil
        if days < 0 { return "vor \(-days) Tagen" }
        if days == 0 { return "Heute" }
        if days == 1 { return "Morgen" }
        return "in \(days) Tagen"
    }

    private func daysColor(_ exam: Exam) -> Color {
        let days = exam.daysUntil
        if days <= 2 { return .red }
        if days <= 7 { return .orange }
        return .secondary
    }

    private func weightString(_ value: Double) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Filter

private enum ExamFilter: String, CaseIterable, Identifiable {
    case upcoming, past, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .upcoming: return "Anstehend"
        case .past: return "Vergangen"
        case .all: return "Alle"
        }
    }
}

// MARK: - Prüfungseditor

private struct ExamEditorSheet: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let existing: Exam?
    @State private var draft: Exam
    @State private var weightText: String
    @State private var validationMessage: String?

    init(existing: Exam?, initialSubjectID: UUID?) {
        self.existing = existing
        let initial = existing ?? Exam(
            title: "",
            subjectID: initialSubjectID ?? UUID(),
            date: DateKit.adding(days: 7, to: DateKit.startOfDay(Date())),
            kind: .classTest
        )
        _draft = State(initialValue: initial)
        _weightText = State(initialValue: String(format: "%.1f", initial.weight))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(existing == nil ? "Neue Prüfung" : "Prüfung bearbeiten", systemImage: "doc.text.magnifyingglass")
                    .font(SWFont.sectionTitle)
                if existing?.isExternal == true {
                    SWBadge(text: "WebUntis", tint: .indigo, symbol: "arrow.triangle.2.circlepath")
                }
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
            }
            .padding(SWSpacing.lg)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    if existing?.isExternal == true {
                        Label("Diese Prüfung stammt aus WebUntis. Beim Speichern wird sie zu einem lokalen Eintrag und nicht mehr automatisch aktualisiert.", systemImage: "arrow.triangle.2.circlepath")
                            .font(SWFont.caption)
                            .foregroundStyle(.indigo)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    labeledField("Titel") {
                        TextField("z. B. Netzwerke & Subnetting", text: $draft.title)
                            .textFieldStyle(.roundedBorder)
                    }

                    HStack(spacing: SWSpacing.md) {
                        labeledField("Fach") {
                            Picker("Fach", selection: $draft.subjectID) {
                                ForEach(store.sortedSubjects) { subject in
                                    Text(subject.name).tag(subject.id)
                                }
                            }
                            .labelsHidden()
                        }
                        labeledField("Art") {
                            Picker("Art", selection: $draft.kind) {
                                ForEach(ExamKind.allCases) { kind in
                                    Text(kind.title).tag(kind)
                                }
                            }
                            .labelsHidden()
                        }
                    }

                    SWFormRow("Datum") {
                        DatePicker("", selection: $draft.date, displayedComponents: .date)
                            .labelsHidden()
                    }

                    SWFormRow("Gewichtung", note: "Für den Notendurchschnitt") {
                        HStack(spacing: SWSpacing.xs) {
                            TextField("1,0", text: $weightText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 66)
                            Stepper("", value: $draft.weight, in: 0.5...10, step: 0.5)
                                .labelsHidden()
                        }
                    }

                    Toggle("Erinnerung aktivieren", isOn: $draft.reminderEnabled)
                        .toggleStyle(.switch)
                        .font(SWFont.body)

                    labeledField("Lernstoff") {
                        TextField("Themen, Kapitel, Unterlagen …", text: $draft.topics, axis: .vertical)
                            .lineLimit(3...6)
                            .textFieldStyle(.roundedBorder)
                    }

                    labeledField("Vorbereitung") {
                        TextField("Geplante Wiederholungen, Übungen …", text: $draft.preparation, axis: .vertical)
                            .lineLimit(2...5)
                            .textFieldStyle(.roundedBorder)
                    }

                    labeledField("Notizen") {
                        TextField("Optional", text: $draft.notes, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                    }

                    if let validationMessage {
                        Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                    }

                    if let existing, let grade = store.data.grades.first(where: { $0.examID == existing.id }) {
                        HStack(spacing: SWSpacing.sm) {
                            Label("Verknüpfte Note", systemImage: "link")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            SWGradeBadge(grade: grade.value, system: store.gradeSystem, size: 28)
                            Text(GradingEngine.displayLong(grade.value, system: store.gradeSystem))
                                .font(SWFont.secondary)
                        }
                        .padding(SWSpacing.sm)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                    }
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.6)

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button(existing == nil ? "Anlegen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(SWSpacing.lg)
        }
        .frame(width: 560, height: 660)
        .background(Color.swCanvas)
        .onChange(of: draft.weight) { _, newValue in
            weightText = String(format: "%.1f", newValue)
        }
        .onAppear {
            if store.subject(draft.subjectID) == nil, let first = store.sortedSubjects.first {
                draft.subjectID = first.id
            }
        }
    }

    private func labeledField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func save() {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            validationMessage = "Bitte gib einen Titel ein."
            return
        }
        guard store.subject(draft.subjectID) != nil else {
            validationMessage = "Bitte wähle ein Fach aus."
            return
        }
        let weight = Double(weightText.replacingOccurrences(of: ",", with: ".")) ?? draft.weight
        guard weight > 0 else {
            validationMessage = "Die Gewichtung muss größer als 0 sein."
            return
        }
        var exam = draft
        exam.title = title
        exam.weight = weight
        if existing?.isExternal == true {
            exam.origin = .manual
            exam.externalID = nil
            exam.lastSyncedAt = nil
        }
        store.upsert(exam, in: \.exams)
        if let existing, var linked = store.data.grades.first(where: { $0.examID == existing.id }) {
            linked.title = title
            linked.subjectID = exam.subjectID
            linked.date = exam.date
            linked.weight = weight
            store.upsert(linked, in: \.grades)
        }
        store.log(existing == nil ? "Prüfung „\(title)“ angelegt" : "Prüfung „\(title)“ bearbeitet", symbol: "doc.text.magnifyingglass")
        app.showToast(existing == nil ? "Prüfung angelegt" : "Prüfung gespeichert")
        NotificationCenterService.shared.reschedule(store: store)
        dismiss()
    }
}

// MARK: - Ergebniserfassung

private struct ExamResultSheet: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let exam: Exam
    @State private var gradeText = ""
    @State private var percentText = ""
    @State private var weightText = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var validationMessage: String?

    private var linkedGrade: Grade? {
        store.data.grades.first { $0.examID == exam.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Ergebnis erfassen", systemImage: "checkmark.seal.fill")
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
            }
            .padding(SWSpacing.lg)

            Divider().opacity(0.6)

            VStack(alignment: .leading, spacing: SWSpacing.md) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(exam.title)
                        .font(SWFont.bodyStrong)
                    Text("\(store.subjectName(exam.subjectID)) · \(exam.kind.title) · \(DateKit.format(exam.date, choice: store.data.settings.dateFormat))")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: SWSpacing.lg) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Note")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: SWSpacing.xs) {
                            TextField("2,0", text: $gradeText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 80)
                                .onSubmit { _ = validate() }
                            SWGradeBadge(grade: Double(gradeText.replacingOccurrences(of: ",", with: ".")), system: store.gradeSystem, size: 32)
                        }
                    }

                    if store.data.settings.showPercentGrades {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Prozent (optional)")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 5) {
                                TextField("85", text: $percentText)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 72)
                                Text("%")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Gewichtung")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        TextField("1,0", text: $weightText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 72)
                    }
                }

                SWFormRow("Datum der Leistung") {
                    DatePicker("", selection: $date, displayedComponents: .date)
                        .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Kommentar")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextField("Optional", text: $note, axis: .vertical)
                        .lineLimit(2...3)
                        .textFieldStyle(.roundedBorder)
                }

                if let validationMessage {
                    Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(SWFont.caption)
                        .foregroundStyle(.orange)
                }

                if let linkedGrade {
                    HStack(spacing: SWSpacing.sm) {
                        Label("Diese Prüfung ist mit einer Note verknüpft.", systemImage: "link")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Verknüpfte Note löschen", role: .destructive) {
                            deleteLinkedGrade(linkedGrade)
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                    }
                    .padding(SWSpacing.sm)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                }
            }
            .padding(SWSpacing.lg)

            Spacer(minLength: 0)

            Divider().opacity(0.6)

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(SWSpacing.lg)
        }
        .frame(width: 520, height: 500)
        .background(Color.swCanvas)
        .onAppear(perform: setup)
    }

    private func setup() {
        let grade = linkedGrade
        let value = grade?.value ?? exam.resultGrade ?? 2.0
        gradeText = GradingEngine.germanString(value)
        percentText = grade?.percent.map { String(format: "%.0f", $0) } ?? ""
        weightText = String(format: "%.1f", grade?.weight ?? exam.weight)
        date = grade?.date ?? exam.date
        note = grade?.note ?? ""
    }

    private func validate() -> Double? {
        let normalized = gradeText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(normalized), (1.0...6.0).contains(value) else {
            validationMessage = "Die Note muss zwischen 1,0 und 6,0 liegen."
            return nil
        }
        validationMessage = nil
        return value
    }

    private func save() {
        guard let value = validate() else { return }
        let weight = Double(weightText.replacingOccurrences(of: ",", with: ".")) ?? exam.weight
        let percent = Double(percentText.replacingOccurrences(of: ",", with: "."))
        var examCopy = exam
        examCopy.resultGrade = value
        examCopy.weight = weight

        if var grade = linkedGrade {
            grade.value = value
            grade.weight = weight
            grade.date = date
            grade.subjectID = exam.subjectID
            grade.title = exam.title
            grade.note = note
            grade.percent = percent
            store.upsert(grade, in: \.grades)
        } else {
            let grade = Grade(
                subjectID: exam.subjectID,
                title: exam.title,
                value: value,
                weight: weight,
                date: date,
                kind: .exam,
                note: note,
                percent: percent,
                examID: exam.id
            )
            store.upsert(grade, in: \.grades)
        }
        store.upsert(examCopy, in: \.exams)
        store.log("Ergebnis für „\(exam.title)“ eingetragen: \(GradingEngine.germanString(value))", symbol: "checkmark.seal")
        app.showToast("Ergebnis gespeichert")
        dismiss()
    }

    private func deleteLinkedGrade(_ grade: Grade) {
        store.delete(id: grade.id, from: \.grades)
        var examCopy = exam
        examCopy.resultGrade = nil
        store.upsert(examCopy, in: \.exams)
        store.log("Verknüpfte Note zu „\(exam.title)“ entfernt", symbol: "link.badge.minus")
        app.showToast("Note entfernt", symbol: "trash")
        dismiss()
    }
}
