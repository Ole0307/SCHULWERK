import SwiftUI

struct ClassesView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var draft = SchoolClass(name: "")
    @State private var hasClass = false
    @State private var newClassmate = ""
    @State private var isDirty = false

    private var weeklyLessons: [Lesson] {
        (1...7).flatMap { store.lessons(weekday: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                SWPageHeader(
                    title: draft.name.isEmpty ? "Meine Klasse" : draft.name,
                    subtitle: hasClass ? "\(draft.program) · \(draft.schoolYear)" : "Noch keine Klasse gespeichert",
                    symbol: "person.3.fill",
                    tint: .cyan
                ) {
                    HStack(spacing: SWSpacing.xs) {
                        if isDirty {
                            SWBadge(text: "Ungespeicherte Änderungen", tint: .orange, symbol: "circle.fill")
                        }
                        Button {
                            save()
                        } label: {
                            Label("Speichern", systemImage: "checkmark")
                        }
                        .buttonStyle(SWPrimaryButtonStyle(tint: .cyan))
                    }
                }

                if !hasClass {
                    SWCard {
                        HStack(spacing: SWSpacing.md) {
                            Image(systemName: "person.3.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Klasse anlegen")
                                    .font(SWFont.bodyStrong)
                                Text("Fülle die Angaben aus und speichere sie. Die Klasse wird anschließend mit deinem Profil verknüpft.")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }

                statsRow

                HStack(alignment: .top, spacing: SWSpacing.lg) {
                    formCard
                        .frame(maxWidth: .infinity)
                    VStack(spacing: SWSpacing.lg) {
                        classmatesCard
                        teachersCard
                    }
                    .frame(width: 330)
                }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.lg)
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.swCanvas)
        .onAppear { syncFromStore() }
        .onChange(of: store.data.activeClass?.id) { _, _ in syncFromStore() }
    }

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Mitschüler:innen",
                value: "\(draft.classmates.count)",
                note: "in der Klasse",
                symbol: "person.3.fill",
                tint: .cyan
            )
            SWStatTile(
                label: "Lehrkräfte",
                value: "\(draft.teacherIDs.count)",
                note: "zugeordnet",
                symbol: "person.2.fill",
                tint: .mint
            )
            SWStatTile(
                label: "Fächer",
                value: "\(store.data.subjects.count)",
                note: "\(store.data.subjects.filter { $0.teacherID != nil }.count) mit Lehrkraft",
                symbol: "book.closed.fill",
                tint: .teal
            )
            SWStatTile(
                label: "Stunden",
                value: "\(weeklyLessons.count)",
                note: "pro Woche",
                symbol: "clock",
                tint: .indigo
            )
        }
    }

    private var formCard: some View {
        SWCard("Klassendaten", symbol: "rectangle.and.pencil.and.ellipsis", tint: .cyan) {
            VStack(spacing: SWSpacing.sm) {
                HStack(spacing: SWSpacing.sm) {
                    field("Klassenbezeichnung", text: $draft.name, placeholder: "z. B. FISI 12a")
                    field("Schuljahr", text: $draft.schoolYear, placeholder: "z. B. 2026/2027", width: 150)
                }
                field("Bildungsgang", text: $draft.program, placeholder: "Fachinformatiker für Systemintegration")

                HStack(spacing: SWSpacing.sm) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Klassenlehrer:in")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Picker("Klassenlehrer:in", selection: $draft.classTeacherID) {
                            Text("Keine Angabe").tag(UUID?.none)
                            ForEach(store.sortedTeachers) { teacher in
                                Text(teacher.name).tag(Optional(teacher.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 260)
                    }
                    field("Raum", text: $draft.room, placeholder: "z. B. B 2.14", width: 150)
                }

                if let classTeacher = store.teacher(draft.classTeacherID) {
                    HStack(spacing: 5) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text("Klassenlehrer:in: \(classTeacher.name)")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Notizen")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $draft.notes)
                        .font(SWFont.body)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 90)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                .strokeBorder(Color.swStroke, lineWidth: 1)
                        )
                }

                HStack {
                    Text("Änderungen werden erst mit „Speichern“ übernommen.")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if isDirty {
                        Button("Verwerfen") {
                            syncFromStore()
                            isDirty = false
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                    }
                }
            }
            .onChange(of: draft) { _, newValue in
                if hasClass, let active = store.data.activeClass {
                    isDirty = newValue != active
                } else {
                    isDirty = true
                }
            }
        }
    }

    private var classmatesCard: some View {
        SWCard("Mitschüler:innen", symbol: "person.3", tint: .cyan) {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if draft.classmates.isEmpty {
                    Text("Noch keine Namen hinterlegt.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(draft.classmates.enumerated()), id: \.offset) { index, name in
                        HStack(spacing: SWSpacing.xs) {
                            Text("\(index + 1).")
                                .font(.system(size: 9, design: .rounded))
                                .foregroundStyle(.tertiary)
                                .frame(width: 18, alignment: .trailing)
                            Text(name)
                                .font(SWFont.secondary)
                            Spacer()
                            SWIconButton(symbol: "xmark", help: "Entfernen", tint: .secondary) {
                                draft.classmates.remove(at: index)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
                HStack(spacing: SWSpacing.xxs) {
                    TextField("Name hinzufügen", text: $newClassmate)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { addClassmate() }
                    Button {
                        addClassmate()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .disabled(newClassmate.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.top, 2)
            }
        }
    }

    private var teachersCard: some View {
        SWCard("Lehrkräfte", symbol: "person.2", tint: .mint) {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if store.sortedTeachers.isEmpty {
                    Text("Lege zuerst Lehrkräfte an.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                    Button("Lehrkräfte öffnen") { app.section = .teachers }
                        .buttonStyle(.link)
                        .font(SWFont.caption)
                } else {
                    ForEach(store.sortedTeachers) { teacher in
                        let isOn = draft.teacherIDs.contains(teacher.id) || draft.classTeacherID == teacher.id
                        Button {
                            if draft.teacherIDs.contains(teacher.id) {
                                draft.teacherIDs.removeAll { $0 == teacher.id }
                            } else {
                                draft.teacherIDs.append(teacher.id)
                            }
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(isOn ? Color.mint : Color.secondary)
                                Text(teacher.name)
                                    .font(SWFont.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if draft.classTeacherID == teacher.id {
                                    SWBadge(text: "Klasse", tint: .cyan)
                                }
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, width: CGFloat? = nil) -> some View {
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

    private func syncFromStore() {
        if let active = store.data.activeClass {
            draft = active
            hasClass = true
        } else {
            draft = SchoolClass(
                name: store.data.student.className.isEmpty ? "Meine Klasse" : store.data.student.className,
                schoolYear: "\(DateKit.calendar.component(.year, from: Date()))/\(DateKit.calendar.component(.year, from: Date()) + 1)",
                program: store.data.student.program
            )
            hasClass = false
        }
        isDirty = false
    }

    private func addClassmate() {
        let name = newClassmate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        draft.classmates.append(name)
        newClassmate = ""
        isDirty = true
    }

    private func save() {
        var updated = draft
        updated.name = updated.name.trimmingCharacters(in: .whitespaces)
        guard !updated.name.isEmpty else {
            app.showToast("Bitte eine Klassenbezeichnung eingeben", symbol: "exclamationmark.triangle.fill")
            return
        }
        updated.classmates = updated.classmates
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if let classTeacherID = updated.classTeacherID, !updated.teacherIDs.contains(classTeacherID) {
            updated.teacherIDs.append(classTeacherID)
        }
        store.update { data in
            data.activeClass = updated
            data.student.className = updated.name
            data.student.program = updated.program
        }
        draft = updated
        hasClass = true
        isDirty = false
        store.log("Klasse „\(updated.name)“ gespeichert", symbol: "person.3.fill")
        app.showToast("Klasse gespeichert")
    }
}

