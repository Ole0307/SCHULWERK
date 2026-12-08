import SwiftUI
import AppKit

private enum SCHHomeworkFilter: String, CaseIterable, Identifiable {
    case open, today, overdue, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: return "Offen"
        case .today: return "Heute"
        case .overdue: return "Überfällig"
        case .done: return "Erledigt"
        }
    }

    /// Erlaubt der visuellen Prüfung, direkt den Abgegeben-Filter zu öffnen.
    static var initialFilter: SCHHomeworkFilter {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("--test-homework-done") ? .done : .open
#else
        .open
#endif
    }
}

struct HomeworkView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var filter: SCHHomeworkFilter = SCHHomeworkFilter.initialFilter
    @State private var search = ""
    @State private var editorContext: HomeworkEditorContext?
    @State private var pendingDelete: Assignment?

    private var homework: [Assignment] {
        store.data.assignments.filter(\.isHomework)
    }

    private var openHomework: [Assignment] {
        homework.filter { $0.status != .done }
    }

    private var visibleHomework: [Assignment] {
        let selected: [Assignment]
        switch filter {
        case .open:
            selected = openHomework
        case .today:
            selected = openHomework.filter { $0.isDueToday || $0.isOverdue }
        case .overdue:
            selected = openHomework.filter(\.isOverdue)
        case .done:
            selected = homework.filter { $0.status == .done }
        }
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return sorted(selected) }
        return sorted(selected.filter { task in
            task.title.lowercased().contains(query)
                || task.details.lowercased().contains(query)
                || task.submissionNote.lowercased().contains(query)
                || store.subjectName(task.subjectID).lowercased().contains(query)
        })
    }

    private var subtitle: String {
        let open = openHomework.count
        let overdue = openHomework.filter(\.isOverdue).count
        guard open > 0 else { return "Keine offenen Hausaufgaben" }
        if overdue > 0 { return "\(open) offen · \(overdue) überfällig" }
        return "\(open) offen"
    }

    var body: some View {
        SWPage(title: "Hausaufgaben", subtitle: subtitle, symbol: "pencil.and.list.clipboard", tint: .mint) {
            statsRow
            filterBar
            if visibleHomework.isEmpty {
                emptyCard
            } else {
                grid
            }
        }
        .sheet(item: $editorContext) { context in
            SCHHomeworkEditor(assignment: context.assignment)
                .id(context.id)
        }
        .confirmationDialog(
            "Hausaufgabe löschen?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { task in
            Button("Löschen", role: .destructive) { delete(task) }
            Button("Abbrechen", role: .cancel) { pendingDelete = nil }
        } message: { task in
            Text("„\(task.title)“ wird dauerhaft entfernt.")
        }
        .onAppear { consumeDeepLink() }
        .onChange(of: app.selectedTaskID) { _, _ in
            consumeDeepLink()
        }
    }

    private func consumeDeepLink() {
        guard let id = app.selectedTaskID,
              let task = store.data.assignments.first(where: { $0.id == id }),
              task.isHomework else { return }
        editorContext = HomeworkEditorContext(assignment: task)
        app.selectedTaskID = nil
    }

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Offen",
                value: "\(openHomework.count)",
                note: "Hausaufgaben",
                symbol: "pencil.and.list.clipboard",
                tint: .mint
            )
            SWStatTile(
                label: "Heute fällig",
                value: "\(openHomework.filter(\.isDueToday).count)",
                note: "bis zum Unterricht",
                symbol: "sun.max.fill",
                tint: .orange
            )
            SWStatTile(
                label: "Überfällig",
                value: "\(openHomework.filter(\.isOverdue).count)",
                note: "noch nicht abgegeben",
                symbol: "exclamationmark.triangle.fill",
                tint: .red
            )
            SWStatTile(
                label: "Abgegeben",
                value: "\(homework.filter { $0.status == .done }.count)",
                note: "mit Nachweis",
                symbol: "tray.and.arrow.up.fill",
                tint: .green
            )
        }
    }

    private var filterBar: some View {
        HStack(spacing: SWSpacing.xs) {
            ForEach(SCHHomeworkFilter.allCases) { item in
                SWFilterChip(
                    title: item.title,
                    isSelected: filter == item,
                    count: count(for: item)
                ) {
                    withAnimation(.easeOut(duration: 0.16)) { filter = item }
                }
            }
            Spacer(minLength: SWSpacing.sm)
            searchField
            Button {
                openNew()
            } label: {
                Label("Neue Hausaufgabe", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Durchsuchen", text: $search)
                .textFieldStyle(.plain)
                .font(SWFont.body)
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
        .frame(width: 190)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var emptyCard: some View {
        SWCard {
            if search.isEmpty {
                SWEmptyState(
                    symbol: "pencil.and.list.clipboard",
                    title: emptyTitle,
                    message: "Hausaufgaben werden mit Fach, Abgabedatum und Erledigungsnachweis dokumentiert.",
                    actionTitle: "Hausaufgabe anlegen",
                    action: { openNew() }
                )
            } else {
                SWEmptyState(
                    symbol: "magnifyingglass",
                    title: "Keine Treffer",
                    message: "Für „\(search)“ wurde keine Hausaufgabe gefunden."
                )
            }
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .open: return "Keine offenen Hausaufgaben"
        case .today: return "Heute nichts abzugeben"
        case .overdue: return "Nichts überfällig"
        case .done: return "Noch nichts abgegeben"
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: SWSpacing.md)], spacing: SWSpacing.md) {
            ForEach(visibleHomework) { task in
                SCHHomeworkCard(
                    task: task,
                    subject: store.subject(task.subjectID),
                    onEdit: { edit(task) },
                    onMarkSubmitted: { markSubmitted(task) },
                    onUnsubmit: { unsubmit(task) },
                    onDuplicate: { duplicate(task) },
                    onDelete: { pendingDelete = task }
                )
            }
        }
    }

    private func sorted(_ tasks: [Assignment]) -> [Assignment] {
        if filter == .done {
            return tasks.sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
        }
        return tasks.sorted(by: SchoolStore.assignmentSort)
    }

    private func count(for filter: SCHHomeworkFilter) -> Int {
        switch filter {
        case .open: return openHomework.count
        case .today: return openHomework.filter { $0.isDueToday || $0.isOverdue }.count
        case .overdue: return openHomework.filter(\.isOverdue).count
        case .done: return homework.filter { $0.status == .done }.count
        }
    }

    private func openNew() {
        editorContext = HomeworkEditorContext(assignment: nil)
    }

    private func edit(_ task: Assignment) {
        // Neue Identität pro Öffnen: Der Editor startet immer mit den
        // aktuellen Werten und nie mit einem alten @State-Snapshot.
        editorContext = HomeworkEditorContext(assignment: task)
    }

    private func markSubmitted(_ task: Assignment) {
        let updated = HomeworkWorkflow.submitted(task)
        store.upsert(updated, in: \.assignments)
        store.log("Hausaufgabe „\(updated.title)“ abgegeben", symbol: "tray.and.arrow.up.fill")
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        store.saveImmediately()
        app.showToast("Als abgegeben markiert", symbol: "tray.and.arrow.up.fill")
    }

    private func unsubmit(_ task: Assignment) {
        let updated = HomeworkWorkflow.reopened(task)
        store.upsert(updated, in: \.assignments)
        store.log("Abgabe für „\(updated.title)“ zurückgenommen", symbol: "arrow.uturn.backward")
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        store.saveImmediately()
        app.showToast("Abgabe zurückgenommen", symbol: "arrow.uturn.backward")
    }

    private func duplicate(_ task: Assignment) {
        var copy = task
        copy.id = UUID()
        copy.title = task.title + " (Kopie)"
        copy.status = .open
        copy.completedAt = nil
        copy.createdAt = Date()
        copy.submissionNote = ""
        store.upsert(copy, in: \.assignments)
        store.log("Hausaufgabe „\(task.title)“ dupliziert", symbol: "doc.on.doc")
        app.showToast("Hausaufgabe dupliziert", symbol: "doc.on.doc")
    }

    private func delete(_ task: Assignment) {
        store.delete(id: task.id, from: \.assignments)
        store.log("Hausaufgabe „\(task.title)“ gelöscht", symbol: "trash")
        pendingDelete = nil
        NotificationCenterService.shared.reschedule(store: store)
        app.showToast("Hausaufgabe gelöscht", symbol: "trash")
    }
}

// MARK: - Karte

private struct HomeworkEditorContext: Identifiable {
    let id = UUID()
    let assignment: Assignment?
}

private struct SCHHomeworkCard: View {
    let task: Assignment
    let subject: Subject?
    let onEdit: () -> Void
    let onMarkSubmitted: () -> Void
    let onUnsubmit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    private var isDone: Bool { task.status == .done }
    private var tint: Color {
        guard let subject else { return .mint }
        return Color(hex: subject.colorHex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.xs) {
                if let subject {
                    HStack(spacing: 4) {
                        Circle().fill(tint).frame(width: 6, height: 6)
                        Text(subject.shortCode)
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.12), in: Capsule())
                } else {
                    SWBadge(text: "Ohne Fach", tint: .secondary)
                }

                if task.priority == .high && !isDone {
                    SWBadge(text: "Wichtig", tint: .red, symbol: "exclamationmark.2")
                }

                Spacer()

                Menu {
                    Button("Bearbeiten", action: onEdit)
                    if isDone {
                        Button("Abgabe zurücknehmen", action: onUnsubmit)
                    } else {
                        Button("Als abgegeben markieren", action: onMarkSubmitted)
                    }
                    Button("Duplizieren", action: onDuplicate)
                    Divider()
                    Button("Löschen", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 20)
            }

            Text(task.title)
                .font(SWFont.bodyStrong)
                .foregroundStyle(isDone ? Color.secondary : Color.primary)
                .strikethrough(isDone, color: .secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)

            if !task.details.isEmpty {
                Text(task.details)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: SWSpacing.xs) {
                dueRow
                Spacer()
                if !task.checklist.isEmpty {
                    Text("\(task.checklist.filter(\.isDone).count)/\(task.checklist.count)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                if !task.attachments.isEmpty {
                    Label("\(task.attachments.count)", systemImage: "paperclip")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.top, 1)

            if isDone {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.green)
                    Text(task.completedAt.map { "Abgegeben am " + DateKit.format($0, choice: .ddMMyyyy) } ?? "Abgegeben")
                        .font(SWFont.tiny)
                        .foregroundStyle(.green)
                }
            } else if !task.submissionNote.isEmpty {
                Text("Nachweis: \(task.submissionNote)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !task.attachments.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(task.attachments.prefix(2)) { attachment in
                        Button {
                            NSWorkspace.shared.open(attachment.homeworkURL(in: store))
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 8))
                                Text(attachment.originalName)
                                    .font(SWFont.tiny)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 1)
            }

            Divider().opacity(0.5).padding(.vertical, 2)

            HStack(spacing: SWSpacing.xs) {
                if isDone {
                    Button("Abgabe zurücknehmen", action: onUnsubmit)
                        .buttonStyle(SWSecondaryButtonStyle())
                } else {
                    Button("Abgeben", action: onMarkSubmitted)
                        .buttonStyle(SWPrimaryButtonStyle(tint: tint))
                }
                Spacer()
                Button("Bearbeiten", action: onEdit)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(SWSpacing.md)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(hovered ? tint.opacity(0.4) : Color.swStroke, lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(tint.opacity(0.65))
                .frame(width: 3)
                .padding(.vertical, 12)
                .padding(.leading, 1)
        }
        .shadow(color: .black.opacity(hovered ? 0.08 : 0.04), radius: hovered ? 10 : 6, y: 3)
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) { onEdit() }
        .contextMenu {
            Button("Bearbeiten", action: onEdit)
            if isDone {
                Button("Abgabe zurücknehmen", action: onUnsubmit)
            } else {
                Button("Als abgegeben markieren", action: onMarkSubmitted)
            }
            Button("Duplizieren", action: onDuplicate)
            Divider()
            Button("Löschen", role: .destructive, action: onDelete)
        }
    }

    @Environment(SchoolStore.self) private var store

    @ViewBuilder
    private var dueRow: some View {
        if let due = task.dueDate {
            HStack(spacing: 3) {
                Image(systemName: task.isOverdue && !isDone ? "exclamationmark.circle.fill" : "calendar")
                    .font(.system(size: 8))
                Text(dueText(due))
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(dueTint(due))
        } else {
            Text("Ohne Abgabedatum")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.tertiary)
        }
    }

    private func dueText(_ due: Date) -> String {
        if isDone { return DateKit.format(due, choice: .ddMMyyyy) }
        if task.isOverdue { return "überfällig · " + DateKit.relativeShort(due) }
        if task.isDueToday { return "heute abgeben" }
        return DateKit.relativeShort(due)
    }

    private func dueTint(_ due: Date) -> Color {
        if isDone { return .secondary }
        if task.isOverdue { return .red }
        if task.isDueToday { return .orange }
        return .secondary
    }
}

private extension Attachment {
    func homeworkURL(in store: SchoolStore) -> URL {
        store.attachmentURL(self)
    }
}

// MARK: - Editor

private struct SCHHomeworkEditor: View {
    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let original: Assignment?

    @State private var title: String
    @State private var details: String
    @State private var subjectID: UUID?
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var priority: TaskPriority
    @State private var status: TaskStatus
    @State private var submissionNote: String
    @State private var attachments: [Attachment]
    @State private var errorText: String?

    init(assignment: Assignment?) {
        self.original = assignment
        let draft = assignment ?? Assignment(title: "", kind: .homework)
        _title = State(initialValue: draft.title)
        _details = State(initialValue: draft.details)
        _subjectID = State(initialValue: draft.subjectID)
        _hasDueDate = State(initialValue: draft.dueDate != nil)
        _dueDate = State(initialValue: draft.dueDate ?? DateKit.adding(days: 2, to: DateKit.startOfDay(Date())))
        _priority = State(initialValue: draft.priority)
        _status = State(initialValue: draft.status)
        _submissionNote = State(initialValue: draft.submissionNote)
        _attachments = State(initialValue: draft.attachments)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "pencil.and.list.clipboard")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                Text(original == nil ? "Neue Hausaufgabe" : "Hausaufgabe bearbeiten")
                    .font(SWFont.sectionTitle)
                Spacer()
                SWIconButton(symbol: "xmark", help: "Schließen") { dismiss() }
            }
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.sm)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    SWCard("Aufgabe") {
                        VStack(alignment: .leading, spacing: SWSpacing.sm) {
                            TextField("Was ist auf?", text: $title)
                                .textFieldStyle(.plain)
                                .font(.system(size: 15, weight: .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

                            TextField("Aufgabenbeschreibung, Seiten, Nummern …", text: $details, axis: .vertical)
                                .textFieldStyle(.plain)
                                .font(SWFont.body)
                                .lineLimit(3...5)
                                .padding(6)
                                .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

                            HStack(spacing: SWSpacing.sm) {
                                Text("Fach")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                Picker("Fach", selection: $subjectID) {
                                    Text("Kein Fach").tag(UUID?.none)
                                    ForEach(store.sortedSubjects) { subject in
                                        Text(subject.name).tag(UUID?.some(subject.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(maxWidth: 260, alignment: .leading)
                                Spacer()
                            }

                            HStack(spacing: SWSpacing.sm) {
                                Text("Priorität")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                Picker("Priorität", selection: $priority) {
                                    ForEach(TaskPriority.allCases) { item in
                                        Text(item.title).tag(item)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(width: 250)
                                Spacer()
                            }
                        }
                    }

                    SWCard("Abgabe") {
                        VStack(alignment: .leading, spacing: SWSpacing.sm) {
                            HStack(spacing: SWSpacing.sm) {
                                Toggle("Abgabedatum", isOn: $hasDueDate)
                                    .toggleStyle(.checkbox)
                                if hasDueDate {
                                    DatePicker("", selection: $dueDate, displayedComponents: [.date])
                                        .labelsHidden()
                                    Text(DateKit.relativeShort(dueDate))
                                        .font(SWFont.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }

                            HStack(spacing: SWSpacing.sm) {
                                Text("Status")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                Picker("Status", selection: $status) {
                                    ForEach(TaskStatus.allCases) { item in
                                        Text(item.title).tag(item)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 180, alignment: .leading)
                                Text(status == .done ? "gilt als abgegeben" : "noch nicht abgegeben")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(status == .done ? .green : .secondary)
                                Spacer()
                                if status == .done, let completed = original?.completedAt {
                                    Text("abgegeben am " + DateKit.format(completed, choice: .ddMMyyyy))
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                    }

                    SWCard("Erledigungsnachweis") {
                        VStack(alignment: .leading, spacing: SWSpacing.xs) {
                            Text("Notiere, wie die Hausaufgabe erledigt wurde – z. B. abgegeben, digital hochgeladen oder besprochen.")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            TextField("z. B. abgegeben, hochgeladen oder besprochen", text: $submissionNote, axis: .vertical)
                                .textFieldStyle(.plain)
                                .font(SWFont.body)
                                .lineLimit(2...4)
                                .padding(6)
                                .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
                                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                        .strokeBorder(Color.swStroke)
                                )
                        }
                    }

                    SWCard("Anhänge") {
                        VStack(alignment: .leading, spacing: SWSpacing.xs) {
                            if attachments.isEmpty {
                                Text("Noch keine Dateien angehängt.")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(attachments) { attachment in
                                HStack(spacing: SWSpacing.xs) {
                                    Image(systemName: "paperclip")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                    Text(attachment.originalName)
                                        .font(SWFont.secondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        NSWorkspace.shared.open(store.attachmentURL(attachment))
                                    } label: {
                                        Image(systemName: "arrow.up.forward.app")
                                            .font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        attachments.removeAll { $0.id == attachment.id }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Button {
                                importAttachments()
                            } label: {
                                Label("Datei anhängen", systemImage: "paperclip.badge.ellipsis")
                            }
                            .buttonStyle(SWSecondaryButtonStyle())
                        }
                    }
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.6)

            HStack(spacing: SWSpacing.sm) {
                if let errorText {
                    Text(errorText)
                        .font(SWFont.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(original == nil ? "Anlegen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.sm)
        }
        .frame(width: 640, height: 720)
        .background(Color.swCanvas)
    }

    private func importAttachments() {
        let panel = NSOpenPanel()
        panel.title = "Anhang auswählen"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            let ext = url.pathExtension
            let storedName = UUID().uuidString + (ext.isEmpty ? "" : "." + ext)
            let destination = store.attachmentsDirectory.appendingPathComponent(storedName)
            do {
                try FileManager.default.copyItem(at: url, to: destination)
                let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
                let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
                attachments.append(Attachment(fileName: storedName, originalName: url.lastPathComponent, byteSize: size))
            } catch {
                errorText = "Anhang konnte nicht kopiert werden."
            }
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorText = "Bitte gib einen Titel ein."
            return
        }
        var task = original ?? Assignment(title: trimmedTitle, kind: .homework)
        task.kind = .homework
        task.title = trimmedTitle
        task.details = details
        task.subjectID = subjectID
        task.priority = priority
        task.status = status
        task.dueDate = hasDueDate ? dueDate : nil
        task.submissionNote = submissionNote
        task.attachments = attachments
        if status == .done {
            if task.completedAt == nil { task.completedAt = Date() }
        } else {
            task.completedAt = nil
        }
        store.upsert(task, in: \.assignments)
        store.log(
            original == nil ? "Hausaufgabe „\(trimmedTitle)“ angelegt" : "Hausaufgabe „\(trimmedTitle)“ bearbeitet",
            symbol: original == nil ? "plus.circle.fill" : "pencil"
        )
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        store.saveImmediately()
        dismiss()
    }
}
