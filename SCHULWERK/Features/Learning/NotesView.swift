import SwiftUI
import AppKit

struct NotesView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selection: UUID?
    @State private var search = ""
    @State private var folderFilter: String?
    @State private var subjectFilter: UUID?
    @State private var favoritesOnly = false
    @State private var showNewFolderSheet = false
    @State private var newFolderName = ""
    @State private var renameFolderTarget: String?
    @State private var renameFolderName = ""
    @State private var deleteTarget: Note?
    @State private var showDeleteConfirm = false

    // MARK: Daten

    private var allNotes: [Note] { store.data.notes }

    private var pinnedCount: Int { allNotes.filter(\.isPinned).count }

    private var folders: [String] {
        var names = Set(allNotes.map(\.folder))
        names.insert("Allgemein")
        return names.sorted { lhs, rhs in
            if lhs == "Allgemein" { return true }
            if rhs == "Allgemein" { return false }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
    }

    private var filteredNotes: [Note] {
        var items = allNotes
        if let folderFilter {
            items = items.filter { $0.folder == folderFilter }
        }
        if favoritesOnly {
            items = items.filter(\.isPinned)
        }
        if let subjectFilter {
            items = items.filter { $0.subjectID == subjectFilter }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            items = items.filter { note in
                note.title.lowercased().contains(query)
                    || note.body.lowercased().contains(query)
                    || note.folder.lowercased().contains(query)
                    || note.tags.joined(separator: " ").lowercased().contains(query)
            }
        }
        return items.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private var subtitle: String {
        let folderPart = subjectFilter.map { store.subjectName($0) }
            ?? folderFilter
            ?? (favoritesOnly ? "Favoriten" : "Alle Notizen")
        return "\(allNotes.count) Notizen · \(folderPart)"
    }

    /// Fächer, zu denen Notizen existieren – plus das aktuell gefilterte Fach.
    private var subjectRows: [Subject] {
        var items = store.sortedSubjects.filter { store.noteCount(for: $0.id) > 0 }
        if let subjectFilter,
           !items.contains(where: { $0.id == subjectFilter }),
           let current = store.subject(subjectFilter) {
            items.append(current)
        }
        return items
    }

    // MARK: Body

    var body: some View {
        VStack(spacing: 0) {
            SWPageHeader(title: "Notizen", subtitle: subtitle, symbol: "note.text", tint: .orange) {
                HStack(spacing: SWSpacing.xs) {
                    Button {
                        createNote()
                    } label: {
                        Label("Neue Notiz", systemImage: "square.and.pencil")
                    }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.md)

            Divider().opacity(0.5)

            HSplitView {
                folderPane
                    .frame(minWidth: 166, idealWidth: 186, maxWidth: 220)
                noteListPane
                    .frame(minWidth: 246, idealWidth: 300, maxWidth: 360)
                editorPane
                    .frame(minWidth: 380, maxWidth: .infinity)
            }
        }
        .background(Color.swCanvas)
        .onAppear {
            applyInitialSelection()
            consumePendingNewNote()
        }
        .onChange(of: app.pendingNewNoteForSubject) { _, _ in consumePendingNewNote() }
        .onChange(of: app.selectedNoteID) { _, newValue in
            guard let newValue, store.data.notes.contains(where: { $0.id == newValue }) else { return }
            if selection != newValue { selection = newValue }
        }
        .onChange(of: selection) { _, newValue in
            if app.selectedNoteID != newValue { app.selectedNoteID = newValue }
        }
        .onChange(of: folderFilter) { _, _ in selectFirstVisibleIfNeeded() }
        .onChange(of: subjectFilter) { _, _ in selectFirstVisibleIfNeeded() }
        .onChange(of: favoritesOnly) { _, _ in selectFirstVisibleIfNeeded() }
        .onChange(of: app.notesSubjectFilter) { _, _ in applyIncomingFilter() }
        .onChange(of: search) { _, _ in selectFirstVisibleIfNeeded() }
        .sheet(isPresented: $showNewFolderSheet) { newFolderSheet }
        .sheet(isPresented: renameFolderPresented) { renameFolderSheet }
        .confirmationDialog("Notiz löschen?", isPresented: $showDeleteConfirm) {
            Button("Löschen", role: .destructive) {
                if let deleteTarget {
                    store.delete(id: deleteTarget.id, from: \.notes)
                    if selection == deleteTarget.id {
                        selection = filteredNotes.first(where: { $0.id != deleteTarget.id })?.id
                    }
                    app.showToast("Notiz gelöscht", symbol: "trash")
                }
                deleteTarget = nil
            }
            Button("Abbrechen", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("„\(deleteTarget?.title ?? "")“ wird dauerhaft entfernt.")
        }
    }

    // MARK: Ordnerleiste

    private var folderPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    folderRow(title: "Alle Notizen", symbol: "tray.full", count: allNotes.count, isSelected: folderFilter == nil && !favoritesOnly) {
                        folderFilter = nil
                        favoritesOnly = false
                    }
                    folderRow(title: "Favoriten", symbol: "pin.fill", count: pinnedCount, isSelected: favoritesOnly) {
                        favoritesOnly = true
                        folderFilter = nil
                    }

                    if !subjectRows.isEmpty {
                        Text("FÄCHER")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(.tertiary)
                            .padding(.top, SWSpacing.md)
                            .padding(.bottom, 3)
                            .padding(.horizontal, SWSpacing.xs)

                        ForEach(subjectRows) { subject in
                            folderRow(
                                title: subject.name,
                                symbol: "book.closed",
                                count: store.noteCount(for: subject.id),
                                isSelected: subjectFilter == subject.id && folderFilter == nil && !favoritesOnly
                            ) {
                                subjectFilter = subject.id
                                folderFilter = nil
                                favoritesOnly = false
                            }
                        }
                    }

                    Text("ORDNER")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.tertiary)
                        .padding(.top, SWSpacing.md)
                        .padding(.bottom, 3)
                        .padding(.horizontal, SWSpacing.xs)

                    ForEach(folders, id: \.self) { folder in
                        folderRow(
                            title: folder,
                            symbol: "folder",
                            count: allNotes.filter { $0.folder == folder }.count,
                            isSelected: folderFilter == folder && !favoritesOnly
                        ) {
                            folderFilter = folder
                            favoritesOnly = false
                        }
                        .contextMenu {
                            Button("Umbenennen …") {
                                renameFolderName = folder
                                renameFolderTarget = folder
                            }
                            if folder != "Allgemein" {
                                Button("Ordner leeren", role: .destructive) {
                                    moveNotes(from: folder, to: "Allgemein")
                                    if folderFilter == folder { folderFilter = nil }
                                    app.showToast("Notizen nach Allgemein verschoben", symbol: "folder")
                                }
                            }
                        }
                    }
                }
                .padding(SWSpacing.sm)
            }
            Spacer(minLength: 0)
            Divider().opacity(0.5)
            Button {
                newFolderName = ""
                showNewFolderSheet = true
            } label: {
                Label("Neuer Ordner", systemImage: "folder.badge.plus")
                    .font(SWFont.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SWSpacing.sm)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
        }
        .background(Color.swSurface)
    }

    private func folderRow(title: String, symbol: String, count: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? store.accentColor : Color.secondary)
                    .frame(width: 15)
                Text(title)
                    .font(SWFont.body)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(count)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, SWSpacing.xs)
            .padding(.vertical, 5)
            .background(isSelected ? store.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Notizenliste

    private var noteListPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Suchen", text: $search)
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
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            .padding(SWSpacing.sm)

            Divider().opacity(0.4)

            if filteredNotes.isEmpty {
                if allNotes.isEmpty {
                    SWEmptyState(
                        symbol: "note.text",
                        title: "Noch keine Notizen",
                        message: "Lege deine erste Notiz an – mit Markdown, Anhängen und Ordnern.",
                        actionTitle: "Notiz anlegen",
                        action: { createNote() }
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    SWEmptyState(
                        symbol: "magnifyingglass",
                        title: "Keine Treffer",
                        message: "Für die aktuelle Auswahl wurden keine Notizen gefunden.",
                        actionTitle: "Filter zurücksetzen",
                        action: {
                            folderFilter = nil
                            favoritesOnly = false
                            search = ""
                        }
                    )
                    .frame(maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if subjectFilter == nil {
                            ForEach(filteredNotes) { note in
                                noteRow(note)
                            }
                        } else {
                            // Innerhalb eines Fachs nach Art gruppiert – Mitschriften,
                            // Inhalte, Aufgaben, Prüfungsvorbereitung, Hinweise.
                            ForEach(NoteCategory.allCases) { category in
                                let items = filteredNotes.filter { $0.category == category }
                                if !items.isEmpty {
                                    HStack(spacing: 4) {
                                        Image(systemName: category.symbol)
                                            .font(.system(size: 8, weight: .semibold))
                                        Text(category.title.uppercased())
                                            .font(.system(size: 9, weight: .semibold))
                                            .tracking(0.5)
                                        Text("\(items.count)")
                                            .font(SWFont.tiny)
                                        Spacer()
                                    }
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, SWSpacing.xs)
                                    .padding(.top, 6)
                                    .padding(.bottom, 2)

                                    ForEach(items) { note in
                                        noteRow(note)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, SWSpacing.xs)
                    .padding(.vertical, SWSpacing.xs)
                }
            }

            Divider().opacity(0.4)
            HStack {
                Text("\(filteredNotes.count) sichtbar")
                Spacer()
                if favoritesOnly {
                    Label("Favoriten", systemImage: "pin.fill")
                }
            }
            .font(SWFont.tiny)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, SWSpacing.sm)
            .padding(.vertical, 5)
        }
        .background(Color.swSurface)
    }

    private func noteRow(_ note: Note) -> some View {
        let isSelected = selection == note.id
        return Button {
            selection = note.id
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(store.accentColor)
                    }
                    Text(note.title.isEmpty ? "Ohne Titel" : note.title)
                        .font(SWFont.bodyStrong)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if let subjectID = note.subjectID {
                        Circle()
                            .fill(store.subjectColor(subjectID))
                            .frame(width: 6, height: 6)
                    }
                }
                Text(note.preview.isEmpty ? "Keine Inhalte" : note.preview)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 4) {
                    if note.category != .note {
                        Image(systemName: note.category.symbol)
                            .font(.system(size: 8))
                            .foregroundStyle(.tertiary)
                        Text(note.category.title)
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Text("·").font(SWFont.tiny).foregroundStyle(.quaternary)
                    }
                    Text(note.folder)
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    Text("·").font(SWFont.tiny).foregroundStyle(.quaternary)
                    Text(DateKit.relativeShort(note.updatedAt))
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if !note.attachments.isEmpty {
                        Image(systemName: "paperclip")
                            .font(.system(size: 8))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, SWSpacing.xs)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? store.accentColor.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(note.isPinned ? "Lösen" : "Anpinnen") {
                var copy = note
                copy.isPinned.toggle()
                store.upsert(copy, in: \.notes)
            }
            Button("Duplizieren") { duplicate(note) }
            Divider()
            Button("Löschen", role: .destructive) {
                deleteTarget = note
                showDeleteConfirm = true
            }
        }
    }

    // MARK: Editor

    @ViewBuilder
    private var editorPane: some View {
        if let selection, store.data.notes.contains(where: { $0.id == selection }) {
            NotesEditorHost(
                noteID: selection,
                onDelete: { note in
                    deleteTarget = note
                    showDeleteConfirm = true
                },
                onDuplicate: { note in duplicate(note) }
            )
            .id(selection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ZStack {
                Color.swSurface
                SWEmptyState(
                    symbol: "note.text",
                    title: "Keine Notiz ausgewählt",
                    message: "Wähle eine Notiz aus der Liste oder lege eine neue an.",
                    actionTitle: "Neue Notiz",
                    action: { createNote() }
                )
            }
        }
    }

    // MARK: Aktionen

    private func applyInitialSelection() {
        if let filter = app.notesSubjectFilter {
            subjectFilter = filter
            folderFilter = nil
            favoritesOnly = false
            search = ""
        }
        if let selected = app.selectedNoteID,
           let note = store.data.notes.first(where: { $0.id == selected }) {
            // Aus der Menüleiste angelegte Notizen sollen sofort sichtbar sein.
            subjectFilter = note.subjectID
            folderFilter = nil
            favoritesOnly = false
            search = ""
            selection = selected
            return
        }
        if selection == nil {
            selection = filteredNotes.first?.id
        }
    }

    /// Aus einer Unterrichts-Einblendung: neue Notiz direkt im Fach anlegen.
    private func consumePendingNewNote() {
        guard let subjectID = app.pendingNewNoteForSubject else { return }
        app.pendingNewNoteForSubject = nil
        subjectFilter = subjectID
        folderFilter = nil
        favoritesOnly = false
        search = ""
        let note = Note(title: "Neue Notiz", folder: "Allgemein", subjectID: subjectID)
        store.upsert(note, in: \.notes)
        store.log("Notiz aus Unterrichtspopup angelegt", symbol: "note.text")
        selection = note.id
        app.selectedNoteID = note.id
    }

    private func applyIncomingFilter() {
        guard let filter = app.notesSubjectFilter else { return }
        subjectFilter = filter
        folderFilter = nil
        favoritesOnly = false
        search = ""
        selectFirstVisibleIfNeeded()
    }

    private func selectFirstVisibleIfNeeded() {
        guard let selection, filteredNotes.contains(where: { $0.id == selection }) else {
            self.selection = filteredNotes.first?.id
            return
        }
    }

    private func createNote(in folder: String? = nil) {
        let targetFolder = folder ?? folderFilter ?? "Allgemein"
        let note = Note(
            title: "Neue Notiz",
            folder: targetFolder,
            subjectID: app.selectedSubjectID
        )
        store.upsert(note, in: \.notes)
        store.log("Notiz angelegt", symbol: "note.text")
        folderFilter = nil
        favoritesOnly = false
        subjectFilter = nil
        search = ""
        selection = note.id
        app.selectedNoteID = note.id
    }

    private func duplicate(_ note: Note) {
        var copy = note
        copy.id = UUID()
        copy.title = note.title.isEmpty ? "Notiz Kopie" : note.title + " Kopie"
        copy.isPinned = false
        copy.createdAt = Date()
        copy.updatedAt = Date()
        store.upsert(copy, in: \.notes)
        selection = copy.id
        app.showToast("Notiz dupliziert", symbol: "doc.on.doc")
    }

    private func moveNotes(from folder: String, to target: String) {
        store.update { data in
            for index in data.notes.indices where data.notes[index].folder == folder {
                data.notes[index].folder = target
            }
        }
    }

    private var renameFolderPresented: Binding<Bool> {
        Binding(
            get: { renameFolderTarget != nil },
            set: { if !$0 { renameFolderTarget = nil } }
        )
    }

    private var newFolderSheet: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Label("Neuer Ordner", systemImage: "folder.badge.plus")
                .font(SWFont.sectionTitle)
            Text("Der Ordner wird mit einer neuen Notiz angelegt.")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextField("Ordnername", text: $newFolderName)
                .textFieldStyle(.plain)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            HStack {
                Spacer()
                Button("Abbrechen") { showNewFolderSheet = false }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button("Anlegen") {
                    let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    createNote(in: name)
                    showNewFolderSheet = false
                    newFolderName = ""
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SWSpacing.xl)
        .frame(width: 380)
        .background(Color.swCanvas)
    }

    private var renameFolderSheet: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Label("Ordner umbenennen", systemImage: "pencil")
                .font(SWFont.sectionTitle)
            TextField("Ordnername", text: $renameFolderName)
                .textFieldStyle(.plain)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            HStack {
                Spacer()
                Button("Abbrechen") { renameFolderTarget = nil }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button("Umbenennen") {
                    guard let old = renameFolderTarget else { return }
                    let name = renameFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, name != old else {
                        renameFolderTarget = nil
                        return
                    }
                    moveNotes(from: old, to: name)
                    if folderFilter == old { folderFilter = name }
                    renameFolderTarget = nil
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .disabled(renameFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SWSpacing.xl)
        .frame(width: 380)
        .background(Color.swCanvas)
    }
}

// MARK: - Editor-Host mit Autospeicherung

struct NotesEditorHost: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    let noteID: UUID
    var onDelete: (Note) -> Void
    var onDuplicate: (Note) -> Void

    @State private var draft: Note?
    @State private var mode: NotesEditorMode = .write

    var body: some View {
        Group {
            if let note = draft {
                NotesEditorContent(
                    note: Binding(get: { draft ?? note }, set: { draft = $0 }),
                    mode: $mode,
                    onDelete: { onDelete(note) },
                    onDuplicate: { onDuplicate(note) }
                )
            } else {
                ZStack {
                    Color.swSurface
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: noteID) {
            draft = store.data.notes.first(where: { $0.id == noteID })
        }
        .onChange(of: draft) { _, newValue in
            guard let newValue else { return }
            var saved = newValue
            saved.updatedAt = Date()
            store.upsert(saved, in: \.notes)
        }
    }
}

enum NotesEditorMode: String, CaseIterable, Identifiable {
    case write = "Schreiben"
    case preview = "Vorschau"
    var id: String { rawValue }
}

struct NotesEditorContent: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @Binding var note: Note
    @Binding var mode: NotesEditorMode
    var onDelete: () -> Void
    var onDuplicate: () -> Void

    @State private var showAttachments = true

    private var folders: [String] {
        var names = Set(store.data.notes.map(\.folder))
        names.insert("Allgemein")
        names.insert(note.folder)
        return names.sorted()
    }

    private var wordCount: Int {
        note.body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    var body: some View {
        VStack(spacing: 0) {
            editorToolbar
            Divider().opacity(0.4)
            metadataBar
            Divider().opacity(0.4)

            Group {
                if mode == .write {
                    TextEditor(text: $note.body)
                        .font(.system(size: 13))
                        .scrollContentBackground(.hidden)
                        .padding(SWSpacing.sm)
                        .background(Color.swSurface)
                } else {
                    ScrollView {
                        NotesMarkdownView(text: note.body, attachmentsDirectory: store.attachmentsDirectory)
                            .padding(SWSpacing.lg)
                    }
                    .background(Color.swSurface)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showAttachments {
                Divider().opacity(0.4)
                attachmentsBar
            }

            Divider().opacity(0.4)
            statusBar
        }
        .background(Color.swSurface)
    }

    private var editorToolbar: some View {
        HStack(spacing: SWSpacing.xs) {
            TextField("Titel", text: $note.title)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(1)

            SWIconButton(
                symbol: note.isPinned ? "pin.fill" : "pin",
                help: note.isPinned ? "Nicht mehr anpinnen" : "Notiz anpinnen",
                tint: note.isPinned ? store.accentColor : .secondary
            ) {
                note.isPinned.toggle()
            }

            Picker("", selection: $mode) {
                ForEach(NotesEditorMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 158)

            Menu {
                Button("Duplizieren", action: onDuplicate)
                Button("Anhänge einblenden/ausblenden") { showAttachments.toggle() }
                Divider()
                Button("Notiz löschen", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, SWSpacing.sm)
    }

    private var metadataBar: some View {
        VStack(spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.sm) {
                Image(systemName: "folder")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .help("Ordner")
                Picker("Ordner", selection: $note.folder) {
                    ForEach(folders, id: \.self) { folder in
                        Text(folder).tag(folder)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 138)

                Image(systemName: "book.closed")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .help("Fach")
                Picker("Fach", selection: $note.subjectID) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 148)

                Spacer(minLength: 2)

                SWIconButton(symbol: "paperclip", help: "Anhang hinzufügen") {
                    let imported = NotesAttachments.importFiles(into: store)
                    if !imported.isEmpty {
                        note.attachments.append(contentsOf: imported)
                        showAttachments = true
                        app.showToast("Anhang hinzugefügt")
                    }
                }
            }

            NotesTextField(label: "Tags", text: tagsBinding, placeholder: "z. B. prüfung, subnetting", width: 44)

            HStack(spacing: SWSpacing.sm) {
                Image(systemName: note.category.symbol)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .help("Art der Notiz")
                Picker("Kategorie", selection: $note.category) {
                    ForEach(NoteCategory.allCases) { category in
                        Text(category.title).tag(category)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 170)

                Divider().frame(height: 12)

                Image(systemName: "calendar")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .help("Bezugsdatum")
                Toggle("Datum", isOn: dateEnabledBinding)
                    .toggleStyle(.checkbox)
                    .font(SWFont.tiny)
                if note.date != nil {
                    DatePicker("", selection: dateBinding, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }

                if !note.lessonContext.isEmpty {
                    Label(note.lessonContext, systemImage: "clock")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help("Unterrichtsstunde, aus der die Notiz entstanden ist")
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, SWSpacing.xs)
        .background(Color.swSurfaceAlt)
    }

    private var dateEnabledBinding: Binding<Bool> {
        Binding(
            get: { note.date != nil },
            set: { enabled in
                note.date = enabled ? DateKit.startOfDay(note.createdAt) : nil
            }
        )
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { note.date ?? DateKit.startOfDay(note.createdAt) },
            set: { note.date = DateKit.startOfDay($0) }
        )
    }

    private var tagsBinding: Binding<String> {
        Binding(
            get: { note.tags.joined(separator: ", ") },
            set: { value in
                note.tags = value
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        )
    }

    private var attachmentsBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            if note.attachments.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "paperclip")
                    Text("Keine Anhänge")
                }
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, SWSpacing.md)
                .padding(.vertical, 7)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: SWSpacing.xs) {
                        ForEach(note.attachments) { attachment in
                            attachmentChip(attachment)
                        }
                    }
                    .padding(.horizontal, SWSpacing.md)
                    .padding(.vertical, SWSpacing.xs)
                }
            }
        }
        .background(Color.swSurfaceAlt)
    }

    private func attachmentChip(_ attachment: Attachment) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "doc.fill")
                .font(.system(size: 9))
                .foregroundStyle(store.accentColor)
            Button {
                NSWorkspace.shared.open(store.attachmentURL(attachment))
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(attachment.originalName)
                        .font(SWFont.tiny)
                        .lineLimit(1)
                    Text(NotesAttachments.formattedSize(attachment.byteSize))
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            Button {
                note.attachments.removeAll { $0.id == attachment.id }
                try? FileManager.default.removeItem(at: store.attachmentURL(attachment))
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
    }

    private var statusBar: some View {
        HStack(spacing: SWSpacing.md) {
            Text("\(wordCount) Wörter")
            Text("\(note.body.count) Zeichen")
            if let subjectID = note.subjectID {
                HStack(spacing: 3) {
                    Circle().fill(store.subjectColor(subjectID)).frame(width: 5, height: 5)
                    Text(store.subjectName(subjectID))
                }
            }
            Spacer()
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle")
                Text("Automatisch gespeichert")
            }
            Text(DateKit.format(Date(), choice: .ddMMyyyy, withTime: true))
        }
        .font(SWFont.tiny)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, 5)
    }
}
