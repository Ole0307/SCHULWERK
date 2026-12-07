import SwiftUI
import AppKit

private enum SCHTasksFilter: String, CaseIterable, Identifiable {
    case today, week, upcoming, overdue, done, all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Heute"
        case .week: return "Diese Woche"
        case .upcoming: return "Demnächst"
        case .overdue: return "Überfällig"
        case .done: return "Erledigt"
        case .all: return "Alle"
        }
    }
}

private enum SCHTasksBucket: String, Identifiable {
    case overdue = "Überfällig"
    case today = "Heute"
    case week = "Diese Woche"
    case later = "Später"
    case undated = "Ohne Datum"
    case done = "Erledigt"

    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .overdue: return .red
        case .today: return .orange
        case .week: return .blue
        case .later: return .teal
        case .undated: return .secondary
        case .done: return .green
        }
    }
}

private struct SCHTasksGroup: Identifiable {
    let bucket: SCHTasksBucket
    let tasks: [Assignment]
    var id: String { bucket.rawValue }
}

struct TasksView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var filter: SCHTasksFilter = .today
    @State private var search = ""
    @State private var editorTarget: Assignment?
    @State private var showEditor = false
    @State private var pendingDelete: Assignment?

    private var allTasks: [Assignment] {
        store.data.assignments.filter { !$0.isHomework }
    }

    private var openTasks: [Assignment] {
        allTasks.filter { $0.status != .done }
    }

    private var visibleTasks: [Assignment] {
        let selected: [Assignment]
        let today = DateKit.startOfDay(Date())
        switch filter {
        case .today:
            selected = openTasks.filter { $0.isDueToday || $0.isOverdue }
        case .week:
            selected = openTasks.filter { task in
                guard let due = task.dueDate else { return false }
                return due <= DateKit.adding(days: 7, to: today)
            }
        case .upcoming:
            selected = openTasks.filter { task in
                guard let due = task.dueDate else { return true }
                return due > DateKit.adding(days: 7, to: today)
            }
        case .overdue:
            selected = openTasks.filter(\.isOverdue)
        case .done:
            selected = allTasks.filter { $0.status == .done }
        case .all:
            selected = allTasks
        }
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else {
            return sorted(selected)
        }
        return sorted(selected.filter { task in
            task.title.lowercased().contains(query)
                || task.details.lowercased().contains(query)
                || store.subjectName(task.subjectID).lowercased().contains(query)
        })
    }

    private var groupedTasks: [SCHTasksGroup] {
        if filter == .done {
            return [SCHTasksGroup(bucket: .done, tasks: visibleTasks)]
        }
        let today = DateKit.startOfDay(Date())
        var buckets: [SCHTasksBucket: [Assignment]] = [:]
        for task in visibleTasks {
            let bucket = bucket(for: task, today: today)
            buckets[bucket, default: []].append(task)
        }
        return [SCHTasksBucket.overdue, .today, .week, .later, .undated, .done].compactMap { bucket in
            guard let tasks = buckets[bucket], !tasks.isEmpty else { return nil }
            return SCHTasksGroup(bucket: bucket, tasks: tasks)
        }
    }

    private var subtitle: String {
        let open = openTasks.count
        let overdue = store.overdueAssignments.filter { !$0.isHomework }.count
        let today = openTasks.filter(\.isDueToday).count
        if open == 0 { return "Alles erledigt – keine offenen Aufgaben" }
        var parts = ["\(open) offen"]
        if today > 0 { parts.append("\(today) heute") }
        if overdue > 0 { parts.append("\(overdue) überfällig") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        SWPage(title: "Aufgaben", subtitle: subtitle, symbol: "checklist", tint: .blue) {
            statsRow
            filterBar
            if visibleTasks.isEmpty {
                emptyCard
            } else {
                taskGroups
            }
        }
        .sheet(isPresented: $showEditor) {
            SCHTasksEditor(assignment: editorTarget)
        }
        .confirmationDialog(
            "Aufgabe löschen?",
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
        .onChange(of: app.pendingNewAssignment) { _, _ in
            openNew()
        }
        .onAppear { consumeDeepLink() }
        .onChange(of: app.selectedTaskID) { _, _ in
            consumeDeepLink()
        }
    }

    private func consumeDeepLink() {
        guard let id = app.selectedTaskID,
              let task = store.data.assignments.first(where: { $0.id == id }) else { return }
        if task.isHomework {
            app.section = .homework
            return
        }
        editorTarget = task
        showEditor = true
        app.selectedTaskID = nil
    }

    // MARK: - Kopfbereich

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Offen",
                value: "\(openTasks.count)",
                note: "Aufgaben insgesamt",
                symbol: "tray.full.fill",
                tint: .blue
            )
            SWStatTile(
                label: "Heute fällig",
                value: "\(openTasks.filter(\.isDueToday).count)",
                note: "bis Tagesende",
                symbol: "sun.max.fill",
                tint: .orange
            )
            SWStatTile(
                label: "Überfällig",
                value: "\(store.overdueAssignments.filter { !$0.isHomework }.count)",
                note: "brauchen Aufmerksamkeit",
                symbol: "exclamationmark.triangle.fill",
                tint: .red
            )
            SWStatTile(
                label: "Erledigt",
                value: "\(allTasks.filter { $0.status == .done }.count)",
                note: "\(Int(store.taskCompletionRate * 100)) % aller Aufgaben",
                symbol: "checkmark.seal.fill",
                tint: .green
            )
        }
    }

    private var filterBar: some View {
        VStack(spacing: SWSpacing.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SWSpacing.xs) {
                    ForEach(SCHTasksFilter.allCases) { item in
                        SWFilterChip(
                            title: item.title,
                            isSelected: filter == item,
                            count: count(for: item)
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) { filter = item }
                        }
                    }
                }
                .padding(.vertical, 1)
            }

            HStack(spacing: SWSpacing.sm) {
                searchField
                Spacer()
                if !openTasks.isEmpty {
                    Text("\(Int(openTasks.filter { $0.priority == .high }.count)) hohe Priorität")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    openNew()
                } label: {
                    Label("Neue Aufgabe", systemImage: "plus")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Aufgaben durchsuchen", text: $search)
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
        .frame(width: 230)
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
                    symbol: "checkmark.circle",
                    title: emptyTitle,
                    message: "Für diesen Filter gibt es keine Aufgaben. Lege eine neue Aufgabe an oder wechsle die Ansicht.",
                    actionTitle: "Aufgabe anlegen",
                    action: { openNew() }
                )
            } else {
                SWEmptyState(
                    symbol: "magnifyingglass",
                    title: "Keine Treffer",
                    message: "Für „\(search)“ wurde keine Aufgabe gefunden."
                )
            }
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .today: return "Heute ist nichts offen"
        case .week: return "Diese Woche ist frei"
        case .upcoming: return "Keine späteren Aufgaben"
        case .overdue: return "Nichts überfällig"
        case .done: return "Noch nichts erledigt"
        case .all: return "Noch keine Aufgaben"
        }
    }

    private var taskGroups: some View {
        VStack(spacing: SWSpacing.md) {
            ForEach(groupedTasks) { group in
                SWCard(padding: 0) {
                    VStack(spacing: 0) {
                        HStack(spacing: SWSpacing.xs) {
                            Circle()
                                .fill(group.bucket.tint)
                                .frame(width: 6, height: 6)
                            Text(group.bucket.rawValue)
                                .font(SWFont.cardTitle)
                            Text("\(group.tasks.count)")
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.swInset, in: Capsule())
                            Spacer()
                        }
                        .padding(.horizontal, SWSpacing.md)
                        .padding(.vertical, SWSpacing.xs)

                        Divider().opacity(0.55)

                        ForEach(group.tasks) { task in
                            SCHTasksRow(
                                task: task,
                                subject: store.subject(task.subjectID),
                                onToggle: { toggle(task) },
                                onEdit: { edit(task) },
                                onDuplicate: { duplicate(task) },
                                onDelete: { pendingDelete = task }
                            )
                            if task.id != group.tasks.last?.id {
                                Divider()
                                    .opacity(0.55)
                                    .padding(.leading, 44)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Logik

    private func sorted(_ tasks: [Assignment]) -> [Assignment] {
        if filter == .done {
            return tasks.sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
        }
        return tasks.sorted(by: SchoolStore.assignmentSort)
    }

    private func count(for filter: SCHTasksFilter) -> Int {
        let today = DateKit.startOfDay(Date())
        switch filter {
        case .today: return openTasks.filter { $0.isDueToday || $0.isOverdue }.count
        case .week: return openTasks.filter { ($0.dueDate ?? .distantFuture) <= DateKit.adding(days: 7, to: today) }.count
        case .upcoming: return openTasks.filter { ($0.dueDate ?? .distantFuture) > DateKit.adding(days: 7, to: today) }.count
        case .overdue: return openTasks.filter(\.isOverdue).count
        case .done: return allTasks.filter { $0.status == .done }.count
        case .all: return allTasks.count
        }
    }

    private func bucket(for task: Assignment, today: Date) -> SCHTasksBucket {
        if task.status == .done { return .done }
        guard let due = task.dueDate else { return .undated }
        if due < today { return .overdue }
        if DateKit.isSameDay(due, today) { return .today }
        if due <= DateKit.adding(days: 7, to: today) { return .week }
        return .later
    }

    private func openNew() {
        editorTarget = nil
        showEditor = true
    }

    private func edit(_ task: Assignment) {
        editorTarget = task
        showEditor = true
    }

    private func toggle(_ task: Assignment) {
        var updated = task
        if updated.status == .done {
            updated.status = .open
            updated.completedAt = nil
            store.upsert(updated, in: \.assignments)
            store.log("Aufgabe „\(updated.title)“ wieder geöffnet", symbol: "arrow.uturn.backward")
        } else {
            updated.status = .done
            updated.completedAt = Date()
            store.upsert(updated, in: \.assignments)
            store.log("Aufgabe „\(updated.title)“ erledigt", symbol: "checkmark.circle.fill")
            if let nextDue = updated.recurrence.nextDate(after: updated.dueDate ?? Date()) {
                var next = updated
                next.id = UUID()
                next.status = .open
                next.completedAt = nil
                next.createdAt = Date()
                next.dueDate = nextDue
                next.checklist = next.checklist.map { ChecklistItem(title: $0.title) }
                store.upsert(next, in: \.assignments)
                store.log("Wiederkehrende Aufgabe für \(DateKit.relativeShort(nextDue)) angelegt", symbol: "arrow.triangle.2.circlepath")
            }
        }
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        app.showToast(updated.status == .done ? "Aufgabe erledigt" : "Aufgabe wieder offen")
    }

    private func duplicate(_ task: Assignment) {
        var copy = task
        copy.id = UUID()
        copy.title = task.title + " (Kopie)"
        copy.createdAt = Date()
        copy.completedAt = nil
        copy.status = .open
        copy.checklist = task.checklist.map { ChecklistItem(title: $0.title) }
        store.upsert(copy, in: \.assignments)
        store.log("Aufgabe „\(task.title)“ dupliziert", symbol: "doc.on.doc")
        app.showToast("Aufgabe dupliziert", symbol: "doc.on.doc")
    }

    private func delete(_ task: Assignment) {
        store.delete(id: task.id, from: \.assignments)
        store.log("Aufgabe „\(task.title)“ gelöscht", symbol: "trash")
        pendingDelete = nil
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        app.showToast("Aufgabe gelöscht", symbol: "trash")
    }
}

// MARK: - Zeile

private struct SCHTasksRow: View {
    let task: Assignment
    let subject: Subject?
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    private var isDone: Bool { task.status == .done }

    var body: some View {
        HStack(alignment: .center, spacing: SWSpacing.sm) {
            Button(action: onToggle) {
                Image(systemName: isDone ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.lefthalf.filled" : "circle"))
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(doneTint)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(isDone ? "Als offen markieren" : "Als erledigt markieren")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(SWFont.bodyStrong)
                        .foregroundStyle(isDone ? Color.secondary : Color.primary)
                        .strikethrough(isDone, color: .secondary)
                        .lineLimit(1)
                    if task.priority == .high && !isDone {
                        Image(systemName: "exclamationmark.2")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.red)
                    }
                }

                HStack(spacing: SWSpacing.xs) {
                    if let subject {
                        subjectChip(subject)
                    }
                    dueLabel
                    if !task.checklist.isEmpty {
                        HStack(spacing: 4) {
                            SWProgressBar(value: task.checklistProgress, tint: isDone ? .green : .accentColor, height: 3)
                                .frame(width: 34)
                            Text("\(task.checklist.filter(\.isDone).count)/\(task.checklist.count)")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    if task.recurrence != .none {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .help(task.recurrence.title)
                    }
                    if !task.attachments.isEmpty {
                        Label("\(task.attachments.count)", systemImage: "paperclip")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer(minLength: SWSpacing.xs)

            if task.estimatedMinutes > 0 && !isDone {
                Text("\(task.estimatedMinutes) min")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            Menu {
                Button("Bearbeiten", action: onEdit)
                Button("Duplizieren", action: onDuplicate)
                Divider()
                Button("Löschen", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 22)
            .help("Weitere Aktionen")
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, 9)
        .background(hovered ? Color.swSurfaceAlt.opacity(0.7) : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) { onEdit() }
        .contextMenu {
            Button("Bearbeiten", action: onEdit)
            Button("Duplizieren", action: onDuplicate)
            Divider()
            Button(isDone ? "Wieder öffnen" : "Als erledigt markieren", action: onToggle)
            Button("Löschen", role: .destructive, action: onDelete)
        }
    }

    private var doneTint: Color {
        if isDone { return .green }
        if task.status == .inProgress { return .orange }
        return .secondary
    }

    private func subjectChip(_ subject: Subject) -> some View {
        let color = Color(hex: subject.colorHex)
        return HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(subject.shortCode)
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 5)
        .padding(.vertical, 1.5)
        .background(color.opacity(0.12), in: Capsule())
    }

    @ViewBuilder
    private var dueLabel: some View {
        if isDone, let completed = task.completedAt {
            HStack(spacing: 3) {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                Text(DateKit.format(completed, choice: .ddMMyyyy))
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.green)
        } else if let due = task.dueDate {
            HStack(spacing: 3) {
                Image(systemName: task.isOverdue ? "exclamationmark.circle.fill" : "calendar")
                    .font(.system(size: 8, weight: .medium))
                Text(dueText(due))
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(dueTint(due))
        } else {
            Text("Ohne Datum")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.tertiary)
        }
    }

    private func dueText(_ due: Date) -> String {
        if task.isOverdue { return "überfällig · " + DateKit.relativeShort(due) }
        if task.isDueToday { return "heute fällig" }
        return DateKit.relativeShort(due)
    }

    private func dueTint(_ due: Date) -> Color {
        if task.isOverdue { return .red }
        if task.isDueToday { return .orange }
        return .secondary
    }
}

// MARK: - Editor

private struct SCHTasksEditor: View {
    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let original: Assignment?

    @State private var title: String
    @State private var details: String
    @State private var kind: AssignmentKind
    @State private var subjectID: UUID?
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var priority: TaskPriority
    @State private var status: TaskStatus
    @State private var recurrence: Recurrence
    @State private var reminderEnabled: Bool
    @State private var estimatedMinutes: Int
    @State private var checklist: [ChecklistItem]
    @State private var attachments: [Attachment]
    @State private var newChecklistTitle = ""
    @State private var errorText: String?

    init(assignment: Assignment?) {
        self.original = assignment
        let draft = assignment ?? Assignment(title: "")
        _title = State(initialValue: draft.title)
        _details = State(initialValue: draft.details)
        _kind = State(initialValue: draft.kind)
        _subjectID = State(initialValue: draft.subjectID)
        _hasDueDate = State(initialValue: draft.dueDate != nil)
        _dueDate = State(initialValue: draft.dueDate ?? DateKit.adding(days: 1, to: DateKit.startOfDay(Date())))
        _priority = State(initialValue: draft.priority)
        _status = State(initialValue: draft.status)
        _recurrence = State(initialValue: draft.recurrence)
        _reminderEnabled = State(initialValue: draft.reminderEnabled)
        _estimatedMinutes = State(initialValue: draft.estimatedMinutes)
        _checklist = State(initialValue: draft.checklist)
        _attachments = State(initialValue: draft.attachments)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)
            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    basicsCard
                    scheduleCard
                    checklistCard
                    attachmentsCard
                }
                .padding(SWSpacing.lg)
            }
            Divider().opacity(0.6)
            footer
        }
        .frame(width: 660, height: 720)
        .background(Color.swCanvas)
    }

    private var header: some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: kind == .homework ? "pencil.and.list.clipboard" : "checklist")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.accentColor)
            Text(original == nil ? "Neue Aufgabe" : "Aufgabe bearbeiten")
                .font(SWFont.sectionTitle)
            Spacer()
            SWIconButton(symbol: "xmark", help: "Schließen") { dismiss() }
        }
        .padding(.horizontal, SWSpacing.lg)
        .padding(.vertical, SWSpacing.sm)
    }

    private var basicsCard: some View {
        SWCard("Details") {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                TextField("Titel der Aufgabe", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

                TextEditor(text: $details)
                    .font(SWFont.body)
                    .frame(height: 70)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if details.isEmpty {
                            Text("Beschreibung (optional)")
                                .font(SWFont.secondary)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 12)
                                .allowsHitTesting(false)
                        }
                    }

                HStack(spacing: SWSpacing.sm) {
                    Text("Art")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .leading)
                    Picker("Art", selection: $kind) {
                        ForEach(AssignmentKind.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                    Spacer()
                }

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
                    Spacer()
                }
            }
        }
    }

    private var scheduleCard: some View {
        SWCard("Termin & Wiederholung") {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack(spacing: SWSpacing.sm) {
                    Toggle("Fällig am", isOn: $hasDueDate)
                        .toggleStyle(.checkbox)
                    if hasDueDate {
                        DatePicker("", selection: $dueDate, displayedComponents: [.date])
                            .labelsHidden()
                    }
                    Spacer()
                    if hasDueDate {
                        Text(DateKit.relativeShort(dueDate))
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: SWSpacing.sm) {
                    Text("Wiederholung")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .leading)
                    Picker("Wiederholung", selection: $recurrence) {
                        ForEach(Recurrence.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 210, alignment: .leading)
                    Spacer()
                }

                HStack(spacing: SWSpacing.sm) {
                    Text("Aufwand")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .leading)
                    Stepper(value: $estimatedMinutes, in: 0...600, step: 15) {
                        Text(estimatedMinutes == 0 ? "Keine Schätzung" : "\(estimatedMinutes) Minuten")
                            .font(SWFont.secondary)
                    }
                    Spacer()
                }

                Toggle("Erinnerung für diese Aufgabe", isOn: $reminderEnabled)
                    .toggleStyle(.checkbox)
                    .font(SWFont.secondary)
            }
        }
    }

    private var checklistCard: some View {
        SWCard("Checkliste") {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if checklist.isEmpty {
                    Text("Noch keine Teilschritte. Checklisten helfen bei größeren Aufgaben.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(checklist) { item in
                    HStack(spacing: SWSpacing.xs) {
                        Button {
                            toggleChecklist(item.id)
                        } label: {
                            Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isDone ? Color.green : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        Text(item.title)
                            .font(SWFont.body)
                            .strikethrough(item.isDone)
                            .foregroundStyle(item.isDone ? Color.secondary : Color.primary)
                        Spacer()
                        Button {
                            checklist.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help("Teilschritt entfernen")
                    }
                    .padding(.vertical, 2)
                }
                HStack(spacing: SWSpacing.xs) {
                    TextField("Teilschritt hinzufügen", text: $newChecklistTitle)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .onSubmit { addChecklistItem() }
                    Button("Hinzufügen") { addChecklistItem() }
                        .buttonStyle(SWSecondaryButtonStyle())
                        .disabled(newChecklistTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private var attachmentsCard: some View {
        SWCard("Anhänge") {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if attachments.isEmpty {
                    Text("Dateien werden lokal im Anhang-Ordner von SCHULWERK gespeichert.")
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
                        .help("Datei öffnen")
                        Button {
                            attachments.removeAll { $0.id == attachment.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                        }
                        .buttonStyle(.plain)
                        .help("Anhang entfernen")
                    }
                    .padding(.vertical, 2)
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

    private var footer: some View {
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

    private func toggleChecklist(_ id: UUID) {
        guard let index = checklist.firstIndex(where: { $0.id == id }) else { return }
        checklist[index].isDone.toggle()
    }

    private func addChecklistItem() {
        let text = newChecklistTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        checklist.append(ChecklistItem(title: text))
        newChecklistTitle = ""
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
                attachments.append(Attachment(
                    fileName: storedName,
                    originalName: url.lastPathComponent,
                    byteSize: size
                ))
            } catch {
                errorText = "Anhang konnte nicht kopiert werden: \(error.localizedDescription)"
            }
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorText = "Bitte gib einen Titel ein."
            return
        }
        var task = original ?? Assignment(title: trimmedTitle, kind: kind)
        task.title = trimmedTitle
        task.details = details
        task.kind = kind
        task.subjectID = subjectID
        task.priority = priority
        task.status = status
        task.dueDate = hasDueDate ? dueDate : nil
        task.recurrence = recurrence
        task.reminderEnabled = reminderEnabled
        task.estimatedMinutes = estimatedMinutes
        task.checklist = checklist
        task.attachments = attachments
        if task.status == .done {
            if task.completedAt == nil { task.completedAt = Date() }
        } else {
            task.completedAt = nil
        }
        store.upsert(task, in: \.assignments)
        store.log(
            original == nil ? "Aufgabe „\(trimmedTitle)“ angelegt" : "Aufgabe „\(trimmedTitle)“ bearbeitet",
            symbol: original == nil ? "plus.circle.fill" : "pencil"
        )
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
        store.saveImmediately()
        dismiss()
    }
}
