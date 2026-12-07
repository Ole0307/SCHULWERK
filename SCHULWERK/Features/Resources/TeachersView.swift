import SwiftUI
import AppKit

struct TeachersView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selectedID: UUID?
    @State private var search = ""

    private var teachers: [Teacher] {
        guard !search.isEmpty else { return store.sortedTeachers }
        return store.sortedTeachers.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.shortCode.localizedCaseInsensitiveContains(search) ||
            $0.email.localizedCaseInsensitiveContains(search)
        }
    }

    private var selectedTeacher: Teacher? {
        guard let selectedID else { return nil }
        return store.data.teachers.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWPageHeader(
                title: "Lehrkräfte",
                subtitle: "\(store.data.teachers.count) Lehrkräfte · \(store.data.subjects.count) Fächer",
                symbol: "person.2.fill",
                tint: .mint
            ) {
                Button {
                    addTeacher()
                } label: {
                    Label("Neue Lehrkraft", systemImage: "plus")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: .mint))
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
            if selectedID == nil { selectedID = teachers.first?.id }
        }
        .onChange(of: teachers.map(\.id)) { _, ids in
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
                TextField("Lehrkräfte durchsuchen", text: $search)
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

            if teachers.isEmpty {
                SWEmptyState(
                    symbol: "person.2",
                    title: search.isEmpty ? "Keine Lehrkräfte" : "Kein Treffer",
                    message: search.isEmpty ? "Lege Lehrkräfte an und ordne ihnen Fächer zu." : "Für „\(search)“ wurde keine Lehrkraft gefunden.",
                    actionTitle: search.isEmpty ? "Lehrkraft anlegen" : nil,
                    action: search.isEmpty ? { addTeacher() } : nil
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(teachers) { teacher in
                            teacherRow(teacher)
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

    private func teacherRow(_ teacher: Teacher) -> some View {
        let isSelected = teacher.id == selectedID
        let lessonCount = store.data.lessons.filter { $0.teacherID == teacher.id }.count
        return Button {
            selectedID = teacher.id
        } label: {
            HStack(spacing: SWSpacing.sm) {
                ZStack {
                    Circle().fill(Color.mint.opacity(0.16))
                    Text(initials(teacher.name))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.mint)
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(teacher.name)
                        .font(SWFont.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(teacher.subjectIDs.count) Fächer · \(lessonCount) Stunden")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !teacher.shortCode.isEmpty {
                    Text(teacher.shortCode)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.swInset, in: Capsule())
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background(isSelected ? store.accentColor.opacity(0.11) : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailPanel: some View {
        if let teacher = selectedTeacher {
            TeacherDetailView(teacher: teacher) {
                selectedID = teachers.first?.id
            }
            .id(teacher.id)
        } else {
            SWCard {
                SWEmptyState(
                    symbol: "person.2",
                    title: "Lehrkraft auswählen",
                    message: "Wähle links eine Lehrkraft aus oder lege eine neue an.",
                    actionTitle: "Neue Lehrkraft",
                    action: { addTeacher() }
                )
            }
        }
    }

    private func addTeacher() {
        let teacher = Teacher(name: "Neue Lehrkraft")
        store.upsert(teacher, in: \.teachers)
        store.log("Lehrkraft angelegt", symbol: "person.2.fill")
        selectedID = teacher.id
        app.showToast("Lehrkraft angelegt")
    }

    private func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "?" : letters.joined().uppercased()
    }
}

// MARK: - Detail

struct TeacherDetailView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    let teacher: Teacher
    let onDeleted: () -> Void

    @State private var draft: Teacher
    @State private var confirmDelete = false
    @State private var isDirty = false

    init(teacher: Teacher, onDeleted: @escaping () -> Void) {
        self.teacher = teacher
        self.onDeleted = onDeleted
        _draft = State(initialValue: teacher)
    }

    private var lessons: [Lesson] {
        store.data.lessons.filter { $0.teacherID == teacher.id }
    }

    private var assignedSubjects: [Subject] {
        store.data.subjects.filter { draft.subjectIDs.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                header
                figures
                formCard
                scheduleCard
                subjectsCard
                dangerCard
            }
            .padding(.bottom, SWSpacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog("Lehrkraft löschen?", isPresented: $confirmDelete) {
            Button("Lehrkraft löschen", role: .destructive) { deleteTeacher() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("„\(teacher.name)“ wird entfernt. Unterrichtsstunden und Fächer bleiben erhalten, verlieren aber die Zuordnung zu dieser Lehrkraft.")
        }
    }

    private var header: some View {
        HStack(spacing: SWSpacing.md) {
            ZStack {
                Circle().fill(Color.mint.opacity(0.16))
                Text(initials(draft.name))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.mint)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.name.isEmpty ? "Ohne Namen" : draft.name)
                    .font(SWFont.sectionTitle)
                Text("\(assignedSubjects.count) Fächer · \(lessons.count) Stunden pro Woche")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                save()
            } label: {
                Label("Speichern", systemImage: "checkmark")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: .mint))
            .disabled(!isDirty)
        }
        .padding(SWSpacing.md)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
    }

    private var figures: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Fächer",
                value: "\(assignedSubjects.count)",
                note: assignedSubjects.prefix(2).map(\.shortCode).joined(separator: ", "),
                symbol: "book.closed.fill",
                tint: .mint
            )
            SWStatTile(
                label: "Stunden",
                value: "\(lessons.count)",
                note: "pro Woche",
                symbol: "clock",
                tint: .indigo
            )
            SWStatTile(
                label: "Räume",
                value: "\(Set(lessons.map(\.room).filter { !$0.isEmpty }).count)",
                note: "im Stundenplan",
                symbol: "door.left.hand.open",
                tint: .teal
            )
            SWStatTile(
                label: "Klassenheft",
                value: "\(store.data.classBook.filter { $0.teacherID == teacher.id }.count)",
                note: "Einträge",
                symbol: "text.book.closed.fill",
                tint: .brown
            )
        }
    }

    private var formCard: some View {
        SWCard("Kontaktdaten", symbol: "person.text.rectangle", tint: .mint) {
            VStack(spacing: SWSpacing.sm) {
                HStack(spacing: SWSpacing.sm) {
                    labeledField("Name", text: $draft.name, placeholder: "Vor- und Nachname")
                    labeledField("Kürzel", text: $draft.shortCode, placeholder: "z. B. BER", width: 100)
                }
                HStack(spacing: SWSpacing.sm) {
                    labeledField("E-Mail", text: $draft.email, placeholder: "name@schule.de")
                    labeledField("Telefon", text: $draft.phone, placeholder: "Optional", width: 170)
                }
                HStack(spacing: SWSpacing.sm) {
                    labeledField("Raum", text: $draft.room, placeholder: "z. B. B 2.14", width: 180)
                    Spacer()
                    if !draft.email.isEmpty {
                        Button {
                            if let url = URL(string: "mailto:\(draft.email)") {
                                _ = NSWorkspace.shared.open(url)
                            }
                        } label: {
                            Label("E-Mail schreiben", systemImage: "envelope")
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Persönliche Notizen")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $draft.notes)
                        .font(SWFont.body)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 70)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                .strokeBorder(Color.swStroke, lineWidth: 1)
                        )
                }
            }
            .onChange(of: draft) { _, _ in isDirty = true }
        }
    }

    private var scheduleCard: some View {
        SWCard("Unterrichtszeiten", symbol: "clock", tint: .indigo) {
            if lessons.isEmpty {
                Text("Im aktuellen Stundenplan sind dieser Lehrkraft keine Stunden zugeordnet.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(sortedLessons) { lesson in
                        HStack(spacing: SWSpacing.sm) {
                            Text(DateKit.weekdayShort(lesson.weekday))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, alignment: .leading)
                            Text(lesson.timeRange)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(.secondary)
                                .frame(width: 100, alignment: .leading)
                            Circle()
                                .fill(store.subjectColor(lesson.subjectID))
                                .frame(width: 6, height: 6)
                            Text(store.subjectName(lesson.subjectID))
                                .font(SWFont.secondary)
                                .lineLimit(1)
                            Spacer()
                            if !lesson.room.isEmpty {
                                Text(lesson.room)
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 4)
                        if lesson.id != sortedLessons.last?.id {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
        }
    }

    private var sortedLessons: [Lesson] {
        lessons.sorted {
            ($0.weekday, $0.startMinutes) < ($1.weekday, $1.startMinutes)
        }
    }

    private var subjectsCard: some View {
        SWCard("Unterrichtsfächer", symbol: "book.closed", tint: .mint) {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if store.sortedSubjects.isEmpty {
                    Text("Es sind noch keine Fächer angelegt.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: SWSpacing.xs)], alignment: .leading, spacing: SWSpacing.xs) {
                        ForEach(store.sortedSubjects) { subject in
                            subjectToggle(subject)
                        }
                    }
                }
                Text("Die Zuordnung wird beim Speichern auch im Fach hinterlegt.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func subjectToggle(_ subject: Subject) -> some View {
        let isOn = draft.subjectIDs.contains(subject.id)
        return Button {
            if isOn {
                draft.subjectIDs.removeAll { $0 == subject.id }
            } else {
                draft.subjectIDs.append(subject.id)
            }
            isDirty = true
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(isOn ? Color(hex: subject.colorHex) : Color.clear)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Color(hex: subject.colorHex), lineWidth: 1))
                VStack(alignment: .leading, spacing: 0) {
                    Text(subject.name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Text(subject.shortCode)
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 11))
                    .foregroundStyle(isOn ? Color.mint : Color.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isOn ? Color.mint.opacity(0.1) : Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                    .strokeBorder(isOn ? Color.mint.opacity(0.3) : Color.swStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var dangerCard: some View {
        SWCard("Lehrkraft entfernen", symbol: "exclamationmark.triangle", tint: .red) {
            HStack {
                Text("Unterrichtsstunden und Fächer bleiben erhalten und werden von der Lehrkraft gelöst.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Lehrkraft löschen") { confirmDelete = true }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .foregroundStyle(.red)
            }
        }
    }

    private func labeledField(_ title: String, text: Binding<String>, placeholder: String, width: CGFloat? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .frame(width: width)
        }
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }

    private func initials(_ name: String) -> String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "?" : letters.joined().uppercased()
    }

    private func save() {
        var updated = draft
        updated.name = updated.name.trimmingCharacters(in: .whitespaces)
        guard !updated.name.isEmpty else {
            app.showToast("Bitte einen Namen eingeben", symbol: "exclamationmark.triangle.fill")
            return
        }
        updated.subjectIDs = Array(Set(updated.subjectIDs))
        store.upsert(updated, in: \.teachers)
        store.update { data in
            for index in data.subjects.indices {
                if updated.subjectIDs.contains(data.subjects[index].id) {
                    data.subjects[index].teacherID = updated.id
                } else if data.subjects[index].teacherID == updated.id {
                    data.subjects[index].teacherID = nil
                }
            }
            if var activeClass = data.activeClass {
                if !activeClass.teacherIDs.contains(updated.id) {
                    activeClass.teacherIDs.append(updated.id)
                }
                data.activeClass = activeClass
            }
        }
        draft = updated
        isDirty = false
        store.log("Lehrkraft „\(updated.name)“ gespeichert", symbol: "person.2.fill")
        app.showToast("Lehrkraft gespeichert")
    }

    private func deleteTeacher() {
        let teacherID = teacher.id
        store.update { data in
            data.teachers.removeAll { $0.id == teacherID }
            for index in data.lessons.indices where data.lessons[index].teacherID == teacherID {
                data.lessons[index].teacherID = nil
            }
            for index in data.subjects.indices where data.subjects[index].teacherID == teacherID {
                data.subjects[index].teacherID = nil
            }
            for index in data.classBook.indices where data.classBook[index].teacherID == teacherID {
                data.classBook[index].teacherID = nil
            }
            if var activeClass = data.activeClass {
                activeClass.teacherIDs.removeAll { $0 == teacherID }
                if activeClass.classTeacherID == teacherID {
                    activeClass.classTeacherID = nil
                }
                data.activeClass = activeClass
            }
        }
        store.log("Lehrkraft „\(teacher.name)“ gelöscht", symbol: "trash")
        app.showToast("Lehrkraft gelöscht")
        onDeleted()
    }
}
