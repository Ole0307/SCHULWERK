import SwiftUI

struct SubjectsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selectedID: UUID?
    @State private var search = ""
    @State private var showArchived = false

    private var subjects: [Subject] {
        let all = store.data.subjects
            .filter { showArchived || !$0.isArchived }
            .sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
        guard !search.isEmpty else { return all }
        return all.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.shortCode.localizedCaseInsensitiveContains(search) ||
            $0.topics.contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    private var selectedSubject: Subject? {
        guard let selectedID else { return nil }
        return store.data.subjects.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWPageHeader(
                title: "Fächer",
                subtitle: "\(store.sortedSubjects.count) Fächer · \(store.sortedTeachers.count) Lehrkräfte",
                symbol: "book.closed.fill",
                tint: .teal
            ) {
                HStack(spacing: SWSpacing.xs) {
                    Toggle("Archiv", isOn: $showArchived)
                        .toggleStyle(.checkbox)
                        .font(SWFont.caption)
                    Button {
                        addSubject()
                    } label: {
                        Label("Neues Fach", systemImage: "plus")
                    }
                    .buttonStyle(SWPrimaryButtonStyle(tint: .teal))
                }
            }

            HStack(alignment: .top, spacing: SWSpacing.lg) {
                listPanel
                detailPanel
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.lg)
        .frame(maxWidth: 1440, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.swCanvas)
        .onAppear {
            if selectedID == nil { selectedID = subjects.first?.id }
        }
        .onChange(of: subjects.map(\.id)) { _, ids in
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = ids.first
            }
        }
    }

    private var listPanel: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                TextField("Fächer durchsuchen", text: $search)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
                if !search.isEmpty {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))

            if subjects.isEmpty {
                SWEmptyState(
                    symbol: "book.closed",
                    title: search.isEmpty ? "Keine Fächer" : "Kein Treffer",
                    message: search.isEmpty ? "Lege dein erstes Unterrichtsfach an." : "Für „\(search)“ wurde kein Fach gefunden.",
                    actionTitle: search.isEmpty ? "Fach anlegen" : nil,
                    action: search.isEmpty ? { addSubject() } : nil
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(subjects) { subject in
                            subjectRow(subject)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(SWSpacing.md)
        .frame(width: 286)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
    }

    private func subjectRow(_ subject: Subject) -> some View {
        let isSelected = subject.id == selectedID
        let average = store.average(for: subject.id)
        return Button {
            selectedID = subject.id
        } label: {
            HStack(spacing: SWSpacing.sm) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(hex: subject.colorHex))
                    .frame(width: 4, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(subject.shortCode)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(hex: subject.colorHex))
                        if subject.isArchived {
                            Image(systemName: "archivebox")
                                .font(.system(size: 8))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Text(subject.name)
                        .font(SWFont.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(store.teacherName(subject.teacherID))
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if average != nil {
                    SWGradeBadge(grade: average, system: store.gradeSystem, size: 24)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(isSelected ? store.accentColor.opacity(0.11) : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailPanel: some View {
        if let subject = selectedSubject {
            SubjectDetailView(subject: subject) {
                selectedID = subjects.first?.id
            }
            .id(subject.id)
        } else {
            SWCard {
                SWEmptyState(
                    symbol: "book.closed",
                    title: "Fach auswählen",
                    message: "Wähle links ein Fach aus oder lege ein neues an.",
                    actionTitle: "Neues Fach",
                    action: { addSubject() }
                )
            }
        }
    }

    private func addSubject() {
        let index = store.data.subjects.count
        var subject = Subject(
            name: "Neues Fach",
            shortCode: "NEU",
            colorHex: SubjectPalette.next(for: index),
            sortIndex: index
        )
        let existingCodes = Set(store.data.subjects.map { $0.shortCode.uppercased() })
        var counter = 1
        var code = "NEU"
        while existingCodes.contains(code) {
            counter += 1
            code = "NEU\(counter)"
        }
        subject.shortCode = code
        store.upsert(subject, in: \.subjects)
        store.log("Fach „Neues Fach“ angelegt", symbol: "book.closed.fill")
        selectedID = subject.id
        app.showToast("Fach angelegt")
    }
}

// MARK: - Detail

struct SubjectDetailView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    let subject: Subject
    let onDeleted: () -> Void

    @State private var draft: Subject
    @State private var newTopic = ""
    @State private var confirmDelete = false
    @State private var isDirty = false

    init(subject: Subject, onDeleted: @escaping () -> Void) {
        self.subject = subject
        self.onDeleted = onDeleted
        _draft = State(initialValue: subject)
    }

    private var lessons: [Lesson] {
        store.data.lessons.filter { $0.subjectID == subject.id }
    }

    private var relatedDocuments: [DocumentRecord] {
        store.data.documents.filter { $0.subjectID == subject.id || $0.tags.contains(subject.shortCode) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                identityHeader
                keyFigures
                editorCard
                topicsCard
                relatedCard
                dangerCard
            }
            .padding(.bottom, SWSpacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog("Fach endgültig löschen?", isPresented: $confirmDelete) {
            Button("Fach und zugehörige Daten löschen", role: .destructive) { deleteSubject() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("„\(subject.name)“ wird entfernt. Zugehörige Noten, Unterrichtsstunden, Prüfungen und Klassenheft-Einträge werden gelöscht. Aufgaben, Notizen und Dokumente bleiben erhalten und verlieren die Fachzuordnung.")
        }
    }

    private var identityHeader: some View {
        HStack(alignment: .center, spacing: SWSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: draft.colorHex).opacity(0.16))
                Text(draft.shortCode)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: draft.colorHex))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 2) {
                Text(draft.name.isEmpty ? "Ohne Namen" : draft.name)
                    .font(SWFont.sectionTitle)
                Text("\(draft.topics.count) Lerninhalte · \(lessons.count) Stunden/Woche · \(store.teacherName(draft.teacherID))")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if draft.isArchived {
                SWBadge(text: "Archiviert", tint: .secondary, symbol: "archivebox")
            }
            Button {
                save()
            } label: {
                Label("Speichern", systemImage: "checkmark")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: .teal))
            .disabled(!isDirty)
        }
        .padding(SWSpacing.md)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
    }

    private var keyFigures: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Durchschnitt",
                value: GradingEngine.display(store.average(for: subject.id), system: store.gradeSystem),
                note: "\(store.grades(for: subject.id).count) Noten",
                symbol: "chart.bar.fill",
                tint: .teal
            )
            SWStatTile(
                label: "Prüfungen",
                value: "\(store.exams(for: subject.id).count)",
                note: "\(store.exams(for: subject.id).filter { $0.resultGrade == nil }.count) offen",
                symbol: "doc.text.fill",
                tint: .pink
            )
            SWStatTile(
                label: "Aufgaben",
                value: "\(store.assignments(for: subject.id).filter { $0.status != .done }.count)",
                note: "offen",
                symbol: "checklist",
                tint: .blue
            )
            SWStatTile(
                label: "Anwesenheit",
                value: percentString(store.attendanceSummary(for: subject.id).quota),
                note: "\(store.attendanceSummary(for: subject.id).missedHours) Fehlstunden",
                symbol: "person.badge.clock.fill",
                tint: .cyan
            )
        }
    }

    private var editorCard: some View {
        SWCard("Fach bearbeiten", symbol: "slider.horizontal.3", tint: .teal) {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack(spacing: SWSpacing.sm) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Name")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        TextField("Fachname", text: $draft.name)
                            .textFieldStyle(.roundedBorder)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Kürzel")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        TextField("Kürzel", text: $draft.shortCode)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                    }
                }

                HStack(spacing: SWSpacing.md) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Lehrkraft")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Picker("Lehrkraft", selection: $draft.teacherID) {
                            Text("Keine Angabe").tag(UUID?.none)
                            ForEach(store.sortedTeachers) { teacher in
                                Text(teacher.name).tag(Optional(teacher.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 240)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Reihenfolge")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            Stepper(value: $draft.sortIndex, in: 0...999) {
                                Text("\(draft.sortIndex)")
                                    .font(SWFont.number)
                            }
                            .labelsHidden()
                            Text("Position")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("Farbe")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(SubjectPalette.colors, id: \.self) { hex in
                            Button {
                                draft.colorHex = hex
                                isDirty = true
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle().strokeBorder(draft.colorHex == hex ? Color.primary.opacity(0.7) : Color.clear, lineWidth: 2)
                                    )
                                    .overlay {
                                        if draft.colorHex == hex {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("Beschreibung")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $draft.details)
                        .font(SWFont.body)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 74)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                .strokeBorder(Color.swStroke, lineWidth: 1)
                        )
                }

                Toggle("Fach archivieren (im Stundenplan ausblenden)", isOn: $draft.isArchived)
                    .toggleStyle(.switch)
                    .font(SWFont.body)
            }
            .onChange(of: draft) { _, _ in isDirty = true }
        }
    }

    private var topicsCard: some View {
        SWCard("Lerninhalte", symbol: "list.bullet.rectangle", tint: .teal) {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if draft.topics.isEmpty {
                    Text("Noch keine Lerninhalte hinterlegt.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(draft.topics.enumerated()), id: \.offset) { index, topic in
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 3))
                                .foregroundStyle(.tertiary)
                            Text(topic)
                                .font(SWFont.body)
                            Spacer()
                            SWIconButton(symbol: "xmark", help: "Entfernen", tint: .secondary) {
                                draft.topics.remove(at: index)
                                isDirty = true
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                HStack(spacing: SWSpacing.xs) {
                    TextField("Neuer Lerninhalt", text: $newTopic)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { addTopic() }
                    Button("Hinzufügen") { addTopic() }
                        .buttonStyle(SWSecondaryButtonStyle())
                        .disabled(newTopic.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.top, 2)
            }
        }
    }

    private var relatedCard: some View {
        SWCard("Verknüpfungen", symbol: "link", tint: .secondary) {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                relatedRow(
                    symbol: "chart.bar.doc.horizontal.fill",
                    tint: .purple,
                    title: "Noten",
                    detail: "\(store.grades(for: subject.id).count) Einträge"
                ) {
                    app.selectedSubjectID = subject.id
                    app.section = .grades
                }
                relatedRow(
                    symbol: "doc.text.magnifyingglass",
                    tint: .pink,
                    title: "Prüfungen",
                    detail: "\(store.exams(for: subject.id).count) Einträge"
                ) {
                    app.selectedSubjectID = subject.id
                    app.section = .exams
                }
                relatedRow(
                    symbol: "checklist",
                    tint: .blue,
                    title: "Aufgaben",
                    detail: "\(store.assignments(for: subject.id).count) Einträge"
                ) {
                    app.selectedSubjectID = subject.id
                    app.section = .tasks
                }
                relatedRow(
                    symbol: "folder.fill",
                    tint: .blue,
                    title: "Dokumente",
                    detail: "\(relatedDocuments.count) Materialien"
                ) {
                    app.section = .documents
                }
                relatedRow(
                    symbol: "text.book.closed.fill",
                    tint: .brown,
                    title: "Klassenheft",
                    detail: "\(store.data.classBook.filter { $0.subjectID == subject.id }.count) Einträge"
                ) {
                    app.section = .classBook
                }
            }
        }
    }

    private func relatedRow(symbol: String, tint: Color, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SWSpacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20)
                Text(title)
                    .font(SWFont.body)
                    .foregroundStyle(.primary)
                Spacer()
                Text(detail)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dangerCard: some View {
        SWCard("Fach entfernen", symbol: "exclamationmark.triangle", tint: .red) {
            HStack {
                Text("Löscht das Fach mit Noten, Stunden, Prüfungen und Klassenheft-Einträgen.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Fach löschen") { confirmDelete = true }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .foregroundStyle(.red)
            }
        }
    }

    private func percentString(_ value: Double) -> String {
        "\(Int((value * 100).rounded())) %"
    }

    private func addTopic() {
        let trimmed = newTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        draft.topics.append(trimmed)
        newTopic = ""
        isDirty = true
    }

    private func save() {
        var updated = draft
        updated.name = updated.name.trimmingCharacters(in: .whitespaces)
        updated.shortCode = updated.shortCode.trimmingCharacters(in: .whitespaces).uppercased()
        guard !updated.name.isEmpty, !updated.shortCode.isEmpty else {
            app.showToast("Name und Kürzel dürfen nicht leer sein", symbol: "exclamationmark.triangle.fill")
            return
        }
        let oldTeacherID = store.data.subjects.first(where: { $0.id == updated.id })?.teacherID
        store.upsert(updated, in: \.subjects)

        // Lehrkraft-Zuordnung beidseitig aktuell halten
        store.update { data in
            for index in data.teachers.indices {
                data.teachers[index].subjectIDs.removeAll { $0 == updated.id }
                if data.teachers[index].id == updated.teacherID {
                    data.teachers[index].subjectIDs.append(updated.id)
                }
            }
            if let oldTeacherID, oldTeacherID != updated.teacherID,
               let index = data.teachers.firstIndex(where: { $0.id == oldTeacherID }) {
                data.teachers[index].subjectIDs.removeAll { $0 == updated.id }
            }
        }
        draft = updated
        isDirty = false
        store.log("Fach „\(updated.name)“ bearbeitet", symbol: "book.closed.fill")
        app.showToast("Fach gespeichert")
    }

    private func deleteSubject() {
        let subjectID = subject.id
        store.update { data in
            data.subjects.removeAll { $0.id == subjectID }
            data.grades.removeAll { $0.subjectID == subjectID }
            data.lessons.removeAll { $0.subjectID == subjectID }
            data.exams.removeAll { $0.subjectID == subjectID }
            data.classBook.removeAll { $0.subjectID == subjectID }
            for index in data.attendance.indices where data.attendance[index].subjectID == subjectID {
                data.attendance[index].subjectID = nil
            }
            for index in data.assignments.indices where data.assignments[index].subjectID == subjectID {
                data.assignments[index].subjectID = nil
            }
            for index in data.notes.indices where data.notes[index].subjectID == subjectID {
                data.notes[index].subjectID = nil
            }
            for index in data.documents.indices where data.documents[index].subjectID == subjectID {
                data.documents[index].subjectID = nil
            }
            for index in data.studyPlans.indices where data.studyPlans[index].subjectID == subjectID {
                data.studyPlans[index].subjectID = nil
            }
            for index in data.decks.indices where data.decks[index].subjectID == subjectID {
                data.decks[index].subjectID = nil
            }
            for index in data.knowledgeArticles.indices where data.knowledgeArticles[index].subjectID == subjectID {
                data.knowledgeArticles[index].subjectID = nil
            }
            for index in data.events.indices where data.events[index].subjectID == subjectID {
                data.events[index].subjectID = nil
            }
            for index in data.teachers.indices {
                data.teachers[index].subjectIDs.removeAll { $0 == subjectID }
            }
        }
        store.log("Fach „\(subject.name)“ gelöscht", symbol: "trash")
        app.showToast("Fach gelöscht")
        onDeleted()
    }
}
