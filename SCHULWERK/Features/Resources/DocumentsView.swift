import SwiftUI
import AppKit
import Quartz
import UniformTypeIdentifiers

private enum DocLayout: String {
    case grid
    case list
}

struct DocumentsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var search = ""
    @State private var category: String?
    @State private var subjectFilter: UUID?
    @State private var favoritesOnly = false
    @State private var tagFilter: String?
    @State private var layout: DocLayout = .grid
    @State private var selection: UUID?
    @State private var editorDocument: DocumentRecord?
    @State private var deleteTarget: DocumentRecord?
    @State private var errorText = ""
    @State private var showError = false
    @State private var isDropTarget = false

    private var categories: [String] {
        let used = Set(store.data.documents.map(\.category)).filter { !$0.isEmpty }
        return Array(Set(DocLibrary.defaultCategories).union(used)).sorted()
    }

    private var tags: [String] {
        Array(Set(store.data.documents.flatMap(\.tags))).sorted()
    }

    private var filteredDocuments: [DocumentRecord] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.data.documents.filter { document in
            if favoritesOnly && !document.isFavorite { return false }
            if let category, document.category != category { return false }
            if let subjectFilter, document.subjectID != subjectFilter { return false }
            if let tagFilter, !document.tags.contains(tagFilter) { return false }
            guard !query.isEmpty else { return true }
            let haystack = [
                document.title,
                document.originalName,
                document.category,
                document.tags.joined(separator: " "),
                store.subjectName(document.subjectID),
                document.extractedText
            ].joined(separator: " ").lowercased()
            return haystack.contains(query)
        }
        .sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
            return lhs.importedAt > rhs.importedAt
        }
    }

    private var selectedDocument: DocumentRecord? {
        guard let selection else { return nil }
        return store.data.documents.first { $0.id == selection }
    }

    private var totalBytes: Int64 {
        store.data.documents.reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            filterBar
            Divider().opacity(0.4)
            HStack(spacing: 0) {
                libraryContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let document = selectedDocument {
                    Divider()
                    DocPreviewPane(
                        document: document,
                        searchQuery: search,
                        onEdit: { editorDocument = document },
                        onDelete: { deleteTarget = document },
                        onOpenPDFTools: {
                            app.selectedDocumentID = document.id
                            app.section = .pdfTools
                        }
                    )
                    .frame(width: 370)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .background(Color.swCanvas)
        .overlay {
            if isDropTarget {
                dropOverlay
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTarget) { providers in
            importProviders(providers)
            return true
        }
        .sheet(item: $editorDocument) { document in
            DocMetadataEditor(document: document)
                .environment(store)
                .environment(app)
        }
        .confirmationDialog(
            "Dokument löschen?",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = deleteTarget {
                Button("„\(target.title)“ löschen", role: .destructive) {
                    delete(target)
                }
            }
            Button("Abbrechen", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Die Datei wird endgültig aus der Bibliothek und dem Dokumentordner entfernt.")
        }
        .alert("Import nicht vollständig", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText)
        }
        .onAppear {
            if selection == nil { selection = app.selectedDocumentID }
        }
        .onChange(of: app.selectedDocumentID) { _, newValue in
            guard let newValue else { return }
            selection = newValue
        }
        .onChange(of: selection) { _, newValue in
            app.selectedDocumentID = newValue
        }
    }

    // MARK: - Kopf & Filter

    private var header: some View {
        SWPageHeader(
            title: "Dokumente",
            subtitle: "\(store.data.documents.count) Dateien · \(DocLibrary.byteString(totalBytes))",
            symbol: "folder.fill",
            tint: .blue
        ) {
            HStack(spacing: SWSpacing.xs) {
                layoutToggle
                SWToolbarDivider()
                Button {
                    presentImportPanel()
                } label: {
                    Label("Importieren", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .help("Dokumente in die Bibliothek importieren")
            }
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.md)
    }

    private var layoutToggle: some View {
        HStack(spacing: 2) {
            ForEach([DocLayout.grid, DocLayout.list], id: \.rawValue) { mode in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { layout = mode }
                } label: {
                    Image(systemName: mode == .grid ? "square.grid.2x2" : "list.bullet")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(layout == mode ? Color.primary : Color.secondary)
                        .frame(width: 26, height: 24)
                        .background(layout == mode ? Color.swSurface : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(mode == .grid ? "Rasteransicht" : "Listenansicht")
            }
        }
        .padding(2)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    private var filterBar: some View {
        VStack(spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.sm) {
                DocSearchField(text: $search)
                    .frame(maxWidth: 300)

                subjectMenu
                tagMenu
                SWFilterChip(
                    title: "Favoriten",
                    isSelected: favoritesOnly,
                    count: store.data.documents.filter(\.isFavorite).count
                ) {
                    favoritesOnly.toggle()
                }
                Spacer(minLength: 0)
                Text("\(filteredDocuments.count) angezeigt")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SWSpacing.xs) {
                    SWFilterChip(title: "Alle", isSelected: category == nil, count: nil) {
                        category = nil
                    }
                    ForEach(categories, id: \.self) { name in
                        SWFilterChip(title: name, isSelected: category == name, count: nil) {
                            category = category == name ? nil : name
                        }
                    }
                    if tagFilter != nil {
                        SWFilterChip(title: "Tag: \(tagFilter ?? "")", isSelected: true, count: nil) {
                            tagFilter = nil
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.sm)
    }

    private var subjectMenu: some View {
        Menu {
            Button("Alle Fächer") { subjectFilter = nil }
            Divider()
            ForEach(store.sortedSubjects) { subject in
                Button {
                    subjectFilter = subject.id
                } label: {
                    Label(subject.name, systemImage: subjectFilter == subject.id ? "checkmark" : "book.closed")
                }
            }
        } label: {
            DocMenuLabel(
                symbol: "book.closed",
                text: subjectFilter.map { store.subjectName($0) } ?? "Alle Fächer",
                isActive: subjectFilter != nil
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var tagMenu: some View {
        Menu {
            Button("Alle Tags") { tagFilter = nil }
            Divider()
            ForEach(tags, id: \.self) { tag in
                Button(tag) { tagFilter = tag }
            }
        } label: {
            DocMenuLabel(symbol: "tag", text: tagFilter ?? "Tags", isActive: tagFilter != nil)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(tags.isEmpty)
    }

    // MARK: - Bibliothek

    @ViewBuilder
    private var libraryContent: some View {
        if store.data.documents.isEmpty {
            SWEmptyState(
                symbol: "folder.badge.plus",
                title: "Noch keine Dokumente",
                message: "Importiere PDFs, Bilder, Office-Dateien oder Textdateien. Alles bleibt lokal auf diesem Mac – inklusive Volltextsuche für PDFs.",
                actionTitle: "Dokumente importieren",
                action: { presentImportPanel() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filteredDocuments.isEmpty {
            SWEmptyState(
                symbol: "magnifyingglass",
                title: "Keine Treffer",
                message: "Für die aktuellen Filter wurden keine Dokumente gefunden.",
                actionTitle: "Filter zurücksetzen",
                action: resetFilters
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if layout == .grid {
            gridContent
        } else {
            listContent
        }
    }

    private var gridContent: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: SWSpacing.sm)], spacing: SWSpacing.sm) {
                ForEach(filteredDocuments) { document in
                    DocGridCard(
                        document: document,
                        isSelected: selection == document.id,
                        isFavorite: document.isFavorite
                    )
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.15)) { selection = document.id }
                    }
                    .onTapGesture(count: 2) { open(document) }
                    .contextMenu { contextMenu(for: document) }
                }
            }
            .padding(SWSpacing.lg)
        }
    }

    private var listContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(filteredDocuments) { document in
                    DocListRow(
                        document: document,
                        isSelected: selection == document.id,
                        isFavorite: document.isFavorite
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { selection = document.id }
                    .onTapGesture(count: 2) { open(document) }
                    .contextMenu { contextMenu(for: document) }
                    if document.id != filteredDocuments.last?.id {
                        Divider().opacity(0.35).padding(.leading, 58)
                    }
                }
            }
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                    .strokeBorder(Color.swStroke, lineWidth: 1)
            )
            .padding(SWSpacing.lg)
        }
    }

    @ViewBuilder
    private func contextMenu(for document: DocumentRecord) -> some View {
        Button("Öffnen") { open(document) }
        Button("Vorschau") { selection = document.id }
        Button("Bearbeiten …") { editorDocument = document }
        if document.kind == .pdf {
            Button("In PDF-Werkzeugen öffnen") {
                app.selectedDocumentID = document.id
                app.section = .pdfTools
            }
        }
        Divider()
        Button("Im Finder zeigen") { reveal(document) }
        Button("Exportieren …") { export(document) }
        Divider()
        Button(document.isFavorite ? "Aus Favoriten entfernen" : "Zu Favoriten") {
            var updated = document
            updated.isFavorite.toggle()
            store.upsert(updated, in: \.documents)
        }
        Divider()
        Button("Löschen …", role: .destructive) { deleteTarget = document }
    }

    private var dropOverlay: some View {
        ZStack {
            Color.accentColor.opacity(0.08)
            VStack(spacing: SWSpacing.sm) {
                Image(systemName: "square.and.arrow.down.on.square")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(store.accentColor)
                Text("Zum Importieren loslassen")
                    .font(SWFont.bodyStrong)
                Text("Die Dateien werden in die Dokumentenbibliothek kopiert.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(SWSpacing.xl)
            .swGlass(cornerRadius: SWRadius.lg)
        }
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous)
                .strokeBorder(store.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(SWSpacing.md)
        )
        .allowsHitTesting(false)
    }

    // MARK: - Aktionen

    private func resetFilters() {
        search = ""
        category = nil
        subjectFilter = nil
        favoritesOnly = false
        tagFilter = nil
    }

    private func presentImportPanel() {
        let panel = NSOpenPanel()
        panel.title = "Dokumente importieren"
        panel.prompt = "Importieren"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK else { return }
        var failures: [String] = []
        var lastImported: DocumentRecord?
        for url in panel.urls {
            do {
                let record = try DocLibrary.importFile(url, into: store, subjectID: subjectFilter)
                lastImported = record
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        if let lastImported {
            selection = lastImported.id
            app.showToast(panel.urls.count > 1 ? "Dokumente importiert" : "Dokument importiert", symbol: "doc.badge.plus")
        }
        if !failures.isEmpty {
            errorText = failures.joined(separator: "\n")
            showError = true
        }
    }

    private func importProviders(_ providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async {
                    do {
                        let record = try DocLibrary.importFile(url, into: store, subjectID: subjectFilter)
                        selection = record.id
                        app.showToast("Dokument importiert", symbol: "doc.badge.plus")
                    } catch {
                        errorText = error.localizedDescription
                        showError = true
                    }
                }
            }
        }
    }

    private func open(_ document: DocumentRecord) {
        let url = store.documentURL(document)
        guard FileManager.default.fileExists(atPath: url.path) else {
            errorText = DocError.missingFile.localizedDescription
            showError = true
            return
        }
        DocLibrary.markOpened(document, store: store)
        NSWorkspace.shared.open(url)
    }

    private func reveal(_ document: DocumentRecord) {
        NSWorkspace.shared.activateFileViewerSelecting([store.documentURL(document)])
    }

    private func export(_ document: DocumentRecord) {
        if DocLibrary.exportCopy(document, store: store) {
            app.showToast("Kopie exportiert", symbol: "square.and.arrow.up")
        }
    }

    private func delete(_ document: DocumentRecord) {
        DocLibrary.deleteFile(for: document, store: store)
        store.delete(id: document.id, from: \.documents)
        store.log("Dokument „\(document.title)“ gelöscht", symbol: "trash")
        if selection == document.id { selection = nil }
        if app.selectedDocumentID == document.id { app.selectedDocumentID = nil }
        deleteTarget = nil
        app.showToast("Dokument gelöscht", symbol: "trash")
    }
}

// MARK: - Suchfeld

struct DocSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Dokumente durchsuchen …", text: $text)
                .textFieldStyle(.plain)
                .font(SWFont.body)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, 5)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                .strokeBorder(Color.swStroke, lineWidth: 1)
        )
    }
}

struct DocMenuLabel: View {
    var symbol: String
    var text: String
    var isActive: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.swSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(isActive ? Color.accentColor.opacity(0.4) : Color.swStroke, lineWidth: 1))
    }
}

// MARK: - Karten & Zeilen

struct DocGridCard: View {
    @Environment(SchoolStore.self) private var store
    var document: DocumentRecord
    var isSelected: Bool
    var isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                        .fill(DocKindStyle.color(document.kind).opacity(0.12))
                    Image(systemName: document.kind.symbol)
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(DocKindStyle.color(document.kind))
                }
                .frame(height: 84)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .overlay(alignment: .topTrailing) {
                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.yellow)
                        .padding(5)
                }
            }

            Text(document.title)
                .font(SWFont.bodyStrong)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 4) {
                if let subject = store.subject(document.subjectID) {
                    Circle().fill(Color(hex: subject.colorHex)).frame(width: 6, height: 6)
                    Text(subject.shortCode)
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                    Text("·").foregroundStyle(.tertiary)
                }
                Text(document.category)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(DocLibrary.byteString(document.byteSize))
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .lineLimit(1)
        }
        .padding(SWSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Color.swStroke, lineWidth: isSelected ? 1.6 : 1)
        )
        .shadow(color: .black.opacity(isSelected ? 0.08 : 0.03), radius: 6, y: 2)
        .contentShape(Rectangle())
    }
}

struct DocListRow: View {
    @Environment(SchoolStore.self) private var store
    var document: DocumentRecord
    var isSelected: Bool
    var isFavorite: Bool

    var body: some View {
        HStack(spacing: SWSpacing.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                    .fill(DocKindStyle.color(document.kind).opacity(0.12))
                Image(systemName: document.kind.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DocKindStyle.color(document.kind))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(document.title)
                        .font(SWFont.body)
                        .lineLimit(1)
                    if isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.yellow)
                    }
                }
                Text("\(document.kind.title) · \(document.category)\(subjectSuffix)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if !document.tags.isEmpty {
                Text(document.tags.prefix(2).map { "#\($0)" }.joined(separator: " "))
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Text(DocLibrary.byteString(document.byteSize))
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .frame(width: 62, alignment: .trailing)
            Text(DateKit.format(document.importedAt, choice: store.data.settings.dateFormat))
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, 7)
        .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
    }

    private var subjectSuffix: String {
        guard let subject = store.subject(document.subjectID) else { return "" }
        return " · \(subject.shortCode)"
    }
}

enum DocKindStyle {
    static func color(_ kind: DocumentKind) -> Color {
        switch kind {
        case .pdf: return .red
        case .image: return .purple
        case .text: return .blue
        case .office: return .teal
        case .presentation: return .orange
        case .other: return .gray
        }
    }
}

// MARK: - Vorschau

struct DocPreviewPane: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    var document: DocumentRecord
    var searchQuery: String
    var onEdit: () -> Void
    var onDelete: () -> Void
    var onOpenPDFTools: () -> Void

    @State private var showFullText = false

    private var fileURL: URL { store.documentURL(document) }
    private var fileExists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                header
                preview
                actions
                metadata
                if !document.extractedText.isEmpty {
                    fullTextSection
                }
                if document.kind == .pdf {
                    bookmarksSection
                }
            }
            .padding(SWSpacing.md)
        }
        .background(Color.swSurface)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(alignment: .top, spacing: SWSpacing.xs) {
                Image(systemName: document.kind.symbol)
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(DocKindStyle.color(document.kind))
                    .frame(width: 30, height: 30)
                    .background(DocKindStyle.color(document.kind).opacity(0.1), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(document.title)
                        .font(SWFont.sectionTitle)
                        .lineLimit(2)
                    Text(document.originalName)
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    var updated = document
                    updated.isFavorite.toggle()
                    store.upsert(updated, in: \.documents)
                } label: {
                    Image(systemName: document.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 12))
                        .foregroundStyle(document.isFavorite ? Color.yellow : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(document.isFavorite ? "Aus Favoriten entfernen" : "Zu Favoriten hinzufügen")
            }
            HStack(spacing: SWSpacing.xxs) {
                SWBadge(text: document.kind.title, tint: DocKindStyle.color(document.kind))
                SWBadge(text: document.category, tint: .secondary)
                if let subject = store.subject(document.subjectID) {
                    SWBadge(text: subject.shortCode, tint: Color(hex: subject.colorHex))
                }
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if fileExists {
            DocQuickLookView(url: fileURL)
                .frame(height: 260)
                .background(Color.swSurfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                        .strokeBorder(Color.swStroke, lineWidth: 1)
                )
        } else {
            VStack(spacing: SWSpacing.xs) {
                Image(systemName: "questionmark.folder")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("Datei nicht gefunden")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 180)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        }
    }

    private var actions: some View {
        HStack(spacing: SWSpacing.xs) {
            Button {
                guard fileExists else { return }
                DocLibrary.markOpened(document, store: store)
                NSWorkspace.shared.open(fileURL)
            } label: {
                Label("Öffnen", systemImage: "arrow.up.right.square")
            }
            .buttonStyle(SWSecondaryButtonStyle())
            .disabled(!fileExists)

            Button {
                onEdit()
            } label: {
                Label("Details", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(SWSecondaryButtonStyle())

            Menu {
                Button("Im Finder zeigen") {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                }
                Button("Kopie exportieren …") {
                    if DocLibrary.exportCopy(document, store: store) {
                        app.showToast("Kopie exportiert", symbol: "square.and.arrow.up")
                    }
                }
                if document.kind == .pdf {
                    Divider()
                    Button("In PDF-Werkzeugen öffnen", action: onOpenPDFTools)
                }
                Divider()
                Button("Löschen …", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 4) {
            DocInfoRow(label: "Größe", value: DocLibrary.byteString(document.byteSize))
            DocInfoRow(label: "Importiert", value: DateKit.format(document.importedAt, choice: .ddMMyyyy, withTime: true, use24h: true))
            if let opened = document.lastOpened {
                DocInfoRow(label: "Zuletzt geöffnet", value: DateKit.format(opened, choice: .ddMMyyyy))
            }
            DocInfoRow(label: "Datei", value: document.fileName)
            if !document.tags.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Text("Tags")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .frame(width: 88, alignment: .leading)
                    Text(document.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(SWFont.tiny)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(SWSpacing.sm)
        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
    }

    private var fullTextSection: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { showFullText.toggle() }
            } label: {
                HStack {
                    Label("Volltext", systemImage: "text.magnifyingglass")
                        .font(SWFont.caption)
                    Spacer()
                    Image(systemName: showFullText ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)

            if showFullText {
                Text(document.extractedText)
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxHeight: 220, alignment: .top)
                Text("\(document.extractedText.count) Zeichen durchsuchbar")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            } else if let snippet = DocSearchSnippet.make(text: document.extractedText, query: searchQuery) {
                Text(snippet)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
    }

    private var bookmarksSection: some View {
        HStack {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(document.bookmarks.isEmpty ? "Keine Lesezeichen" : "\(document.bookmarks.count) Lesezeichen")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("PDF-Werkzeuge") { onOpenPDFTools() }
                .buttonStyle(.link)
                .font(SWFont.caption)
        }
    }
}

struct DocInfoRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                .frame(width: 88, alignment: .leading)
            Text(value)
                .font(SWFont.tiny)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
    }
}

enum DocSearchSnippet {
    static func make(text: String, query: String) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, !text.isEmpty else { return nil }
        guard let range = text.range(of: trimmed, options: .caseInsensitive) else { return nil }
        let lower = text.index(range.lowerBound, offsetBy: -90, limitedBy: text.startIndex) ?? text.startIndex
        let upper = text.index(range.upperBound, offsetBy: 140, limitedBy: text.endIndex) ?? text.endIndex
        let snippet = text[lower..<upper].replacingOccurrences(of: "\n", with: " ")
        return "… " + snippet + " …"
    }
}

// MARK: - Quick Look

struct DocQuickLookView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> NSView {
        if let view = QLPreviewView(frame: .zero, style: .normal) {
            view.autostarts = true
            view.previewItem = url as NSURL
            return view
        }
        return NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? QLPreviewView else { return }
        view.previewItem = url as NSURL
    }
}

// MARK: - Metadaten

struct DocMetadataEditor: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let document: DocumentRecord
    @State private var title: String
    @State private var category: String
    @State private var subjectID: UUID?
    @State private var tagsText: String
    @State private var isFavorite: Bool

    init(document: DocumentRecord) {
        self.document = document
        _title = State(initialValue: document.title)
        _category = State(initialValue: document.category)
        _subjectID = State(initialValue: document.subjectID)
        _tagsText = State(initialValue: document.tags.joined(separator: ", "))
        _isFavorite = State(initialValue: document.isFavorite)
    }

    private var categories: [String] {
        let used = Set(store.data.documents.map(\.category)).filter { !$0.isEmpty }
        return Array(Set(DocLibrary.defaultCategories).union(used)).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Label("Dokument bearbeiten", systemImage: "slider.horizontal.3")
                    .font(SWFont.sectionTitle)
                Spacer()
                Text(document.kind.title)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            VStack(spacing: SWSpacing.sm) {
                editorRow("Titel") {
                    TextField("Titel", text: $title)
                        .textFieldStyle(.roundedBorder)
                }
                editorRow("Kategorie") {
                    Picker("", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                editorRow("Fach") {
                    Picker("", selection: $subjectID) {
                        Text("Kein Fach").tag(UUID?.none)
                        ForEach(store.sortedSubjects) { subject in
                            Text(subject.name).tag(UUID?.some(subject.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                editorRow("Tags") {
                    TextField("z. B. netzwerk, prüfung", text: $tagsText)
                        .textFieldStyle(.roundedBorder)
                }
                editorRow("Favorit") {
                    Toggle("", isOn: $isFavorite)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Datei: \(document.originalName)")
                Text("Beim Ändern des Titels wird die Datei im Dokumentordner umbenannt.")
            }
            .font(SWFont.tiny)
            .foregroundStyle(.tertiary)

            Divider()

            HStack {
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 480)
        .background(Color.swCanvas)
    }

    private func editorRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: SWSpacing.md) {
            Text(label)
                .font(SWFont.body)
                .frame(width: 90, alignment: .leading)
            content()
        }
    }

    private func save() {
        let latest = store.data.documents.first(where: { $0.id == document.id }) ?? document
        var updated = DocLibrary.rename(latest, to: title, store: store)
        updated.category = category
        updated.subjectID = subjectID
        updated.isFavorite = isFavorite
        updated.tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        store.upsert(updated, in: \.documents)
        store.log("Dokument „\(updated.title)“ bearbeitet", symbol: "doc.badge.gearshape")
        app.showToast("Dokument aktualisiert")
        dismiss()
    }
}
