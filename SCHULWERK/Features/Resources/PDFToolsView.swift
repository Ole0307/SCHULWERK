import SwiftUI
import AppKit
import PDFKit
import Combine
import UniformTypeIdentifiers

// MARK: - Arbeitsbereich

final class PDFWorkspace: ObservableObject {
    let pdfView = PDFView()
    @Published var pageIndex = 0
    @Published var pageCount = 0
    @Published var zoomPercent = 100
    @Published var annotationCount = 0
    @Published var searchResults: [PDFSelection] = []
    @Published var searchIndex = 0
    @Published var searchQuery = ""
    @Published var isContinuous = true

    private var cancellable: AnyCancellable?
    private var thumbnailCache: [Int: NSImage] = [:]

    init() {
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = .clear
        pdfView.displaysPageBreaks = true
        cancellable = NotificationCenter.default.publisher(for: .PDFViewPageChanged, object: pdfView)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncFromView()
            }
    }

    var document: PDFDocument? { pdfView.document }

    func load(url: URL) {
        let document = PDFDocument(url: url)
        pdfView.document = document
        pageCount = document?.pageCount ?? 0
        pageIndex = 0
        searchResults = []
        searchQuery = ""
        searchIndex = 0
        thumbnailCache = [:]
        pdfView.autoScales = true
        pdfView.displayMode = isContinuous ? .singlePageContinuous : .singlePage
        if let first = document?.page(at: 0) {
            pdfView.go(to: first)
        }
        syncFromView()
    }

    func unload() {
        pdfView.document = nil
        pageCount = 0
        pageIndex = 0
        annotationCount = 0
        searchResults = []
        thumbnailCache = [:]
    }

    func thumbnail(at index: Int, size: CGSize) -> NSImage? {
        if let cached = thumbnailCache[index] { return cached }
        guard let page = pdfView.document?.page(at: index) else { return nil }
        let image = page.thumbnail(of: size, for: .mediaBox)
        thumbnailCache[index] = image
        return image
    }

    func pageIndex(for selection: PDFSelection) -> Int? {
        guard let document = pdfView.document, let page = selection.pages.first else { return nil }
        return document.index(for: page)
    }

    func snippet(for selection: PDFSelection, limit: Int = 90) -> String {
        let text = (selection.string ?? "").replacingOccurrences(of: "\n", with: " ")
        return String(text.prefix(limit))
    }

    func syncFromView() {
        guard let document = pdfView.document, let current = pdfView.currentPage else {
            pageIndex = 0
            annotationCount = 0
            return
        }
        pageIndex = document.index(for: current)
        annotationCount = current.annotations.filter { $0.type == PDFAnnotationSubtype.highlight.rawValue }.count
        let zoom = Int((pdfView.scaleFactor * 100).rounded())
        zoomPercent = max(10, min(800, zoom))
    }

    func goToPage(_ index: Int) {
        guard let document = pdfView.document, index >= 0, index < document.pageCount,
              let page = document.page(at: index) else { return }
        pdfView.go(to: page)
        syncFromView()
    }

    func nextPage() { goToPage(pageIndex + 1) }
    func previousPage() { goToPage(pageIndex - 1) }

    func zoomIn() {
        pdfView.autoScales = false
        pdfView.scaleFactor = min(8, pdfView.scaleFactor * 1.25)
        syncFromView()
    }

    func zoomOut() {
        pdfView.autoScales = false
        pdfView.scaleFactor = max(0.1, pdfView.scaleFactor / 1.25)
        syncFromView()
    }

    func fit() {
        pdfView.autoScales = true
        syncFromView()
    }

    func toggleLayout() {
        isContinuous.toggle()
        pdfView.displayMode = isContinuous ? .singlePageContinuous : .singlePage
        syncFromView()
    }

    func search(_ query: String) {
        searchQuery = query
        searchResults = []
        searchIndex = 0
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, let document = pdfView.document else { return }
        let results = document.findString(trimmed, withOptions: [.caseInsensitive])
        searchResults = results
        if let first = results.first {
            jump(to: first)
        }
    }

    func jump(to selection: PDFSelection) {
        pdfView.setCurrentSelection(selection, animate: true)
        pdfView.go(to: selection)
        syncFromView()
    }

    func stepSearch(_ delta: Int) {
        guard !searchResults.isEmpty else { return }
        searchIndex = (searchIndex + delta + searchResults.count) % searchResults.count
        jump(to: searchResults[searchIndex])
    }

    func clearSearch() {
        searchQuery = ""
        searchResults = []
        searchIndex = 0
        pdfView.setCurrentSelection(nil, animate: false)
    }

    /// Fügt eine Markierung auf der aktuellen Seite hinzu und schreibt die Datei.
    func addHighlight(to url: URL) -> Bool {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return false }
        let bounds = page.bounds(for: .mediaBox)
        let width = max(80, bounds.width - 72)
        let rect = CGRect(x: bounds.minX + 36, y: bounds.midY - 10, width: width, height: 22)
        let annotation = PDFAnnotation(bounds: rect, forType: .highlight, withProperties: nil)
        annotation.color = NSColor.systemYellow.withAlphaComponent(0.45)
        page.addAnnotation(annotation)
        syncFromView()
        return document.write(to: url)
    }

    func removeHighlights(on url: URL) -> Bool {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return false }
        for annotation in page.annotations where annotation.type == PDFAnnotationSubtype.highlight.rawValue {
            page.removeAnnotation(annotation)
        }
        syncFromView()
        return document.write(to: url)
    }

    var currentHighlights: [PDFAnnotation] {
        guard let page = pdfView.currentPage else { return [] }
        return page.annotations.filter { $0.type == PDFAnnotationSubtype.highlight.rawValue }
    }

    func remove(annotation: PDFAnnotation, from url: URL) -> Bool {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return false }
        page.removeAnnotation(annotation)
        syncFromView()
        return document.write(to: url)
    }

    func pageString(at index: Int) -> String {
        guard let page = pdfView.document?.page(at: index), let text = page.string else { return "" }
        return text
    }
}

// MARK: - Ansicht

enum PDFConfirmAction: Identifiable {
    case removeHighlights
    case deleteDocument(DocumentRecord)

    var id: String {
        switch self {
        case .removeHighlights: return "highlights"
        case .deleteDocument(let document): return "delete-\(document.id)"
        }
    }

    var title: String {
        switch self {
        case .removeHighlights: return "PDF-Markierungen entfernen?"
        case .deleteDocument: return "PDF aus Bibliothek löschen?"
        }
    }

    var message: String {
        switch self {
        case .removeHighlights: return "Alle Markierungen der aktuellen Seite werden direkt in der PDF-Datei gelöscht."
        case .deleteDocument: return "Die PDF-Datei wird endgültig aus der Bibliothek und dem Dokumentordner entfernt."
        }
    }
}

enum PDFSidebarTab: String, CaseIterable, Identifiable {
    case bookmarks = "Lesezeichen"
    case pages = "Seiten"
    case info = "Info"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .bookmarks: return "bookmark"
        case .pages: return "square.grid.2x2"
        case .info: return "info.circle"
        }
    }
}

struct PDFToolsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @StateObject private var workspace = PDFWorkspace()
    @State private var selectedID: UUID?
    @State private var sidebarTab: PDFSidebarTab = .bookmarks
    @State private var searchText = ""
    @State private var goToPageText = ""
    @State private var showEditor = false
    @State private var showError = false
    @State private var errorText = ""
    @State private var confirmAction: PDFConfirmAction?

    private var pdfDocuments: [DocumentRecord] {
        store.data.documents
            .filter { $0.kind == .pdf }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var selectedRecord: DocumentRecord? {
        guard let selectedID else { return nil }
        return store.data.documents.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            if pdfDocuments.isEmpty {
                emptyLibrary
            } else if let record = selectedRecord {
                workspaceView(record: record)
            } else {
                selectionPrompt
            }
        }
        .background(Color.swCanvas)
        .onAppear {
            if let external = app.selectedDocumentID, pdfDocuments.contains(where: { $0.id == external }) {
                selectedID = external
            } else if selectedID == nil {
                selectedID = pdfDocuments.first?.id
            }
            loadIfNeeded()
        }
        .onChange(of: selectedID) { _, _ in
            loadIfNeeded()
        }
        .onChange(of: app.selectedDocumentID) { _, newValue in
            guard let newValue, newValue != selectedID,
                  pdfDocuments.contains(where: { $0.id == newValue }) else { return }
            selectedID = newValue
        }
        .onChange(of: selectedRecord?.fileName) { _, _ in
            // Nach einer Umbenennung muss die Datei neu geladen werden, damit
            // Markierungen nicht unter dem alten Dateinamen gespeichert werden.
            loadIfNeeded()
        }
        .onChange(of: workspace.pageIndex) { _, newValue in
            goToPageText = "\(newValue + 1)"
        }
        .sheet(isPresented: $showEditor) {
            if let record = selectedRecord {
                DocMetadataEditor(document: record)
                    .environment(store)
                    .environment(app)
            }
        }
        .alert("PDF-Werkzeug", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText)
        }
    }

    private var header: some View {
        SWPageHeader(
            title: "PDF-Werkzeuge",
            subtitle: "\(pdfDocuments.count) PDFs · \(totalBookmarks) Lesezeichen",
            symbol: "doc.richtext.fill",
            tint: .red
        ) {
            HStack(spacing: SWSpacing.xs) {
                documentPicker
                SWToolbarDivider()
                Button {
                    importPDFs()
                } label: {
                    Label("PDF importieren", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            }
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.md)
    }

    private var documentPicker: some View {
        Menu {
            ForEach(pdfDocuments) { document in
                Button {
                    selectedID = document.id
                } label: {
                    if document.id == selectedID {
                        Label(document.title, systemImage: "checkmark")
                    } else {
                        Text(document.title)
                    }
                }
            }
        } label: {
            DocMenuLabel(
                symbol: "doc.richtext",
                text: selectedRecord?.title ?? "PDF auswählen",
                isActive: selectedRecord != nil
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var totalBookmarks: Int {
        pdfDocuments.reduce(0) { $0 + $1.bookmarks.count }
    }

    private var emptyLibrary: some View {
        SWEmptyState(
            symbol: "doc.richtext",
            title: "Keine PDFs in der Bibliothek",
            message: "Importiere ein PDF, um Seiten zu durchblättern, Text zu suchen, Lesezeichen zu setzen und Markierungen hinzuzufügen.",
            actionTitle: "PDF importieren",
            action: { importPDFs() }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var selectionPrompt: some View {
        VStack(spacing: SWSpacing.md) {
            SWEmptyState(
                symbol: "doc.text.magnifyingglass",
                title: "PDF auswählen",
                message: "Wähle oben ein Dokument aus oder importiere ein neues PDF."
            )
            if !pdfDocuments.isEmpty {
                ScrollView {
                    VStack(spacing: SWSpacing.xs) {
                        ForEach(pdfDocuments) { document in
                            Button {
                                selectedID = document.id
                            } label: {
                                HStack(spacing: SWSpacing.xs) {
                                    Image(systemName: "doc.richtext.fill")
                                        .foregroundStyle(.red)
                                    Text(document.title)
                                        .font(SWFont.body)
                                    Spacer()
                                    Text("\(document.bookmarks.count) Lesezeichen")
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, SWSpacing.md)
                                .padding(.vertical, 8)
                                .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 520)
                }
            }
        }
        .padding(SWSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func workspaceView(record: DocumentRecord) -> some View {
        VStack(spacing: 0) {
            viewerToolbar(record: record)
            if !workspace.searchResults.isEmpty {
                searchResultStrip
                Divider().opacity(0.3)
            }
            Divider().opacity(0.4)
            HStack(spacing: 0) {
                PDFSidebar(
                    tab: $sidebarTab,
                    record: record,
                    workspace: workspace,
                    onEdit: { showEditor = true }
                )
                .frame(width: 252)
                Divider()
                ZStack(alignment: .top) {
                    PDFKitContainer(workspace: workspace)
                        .background(Color.swSurfaceAlt)
                    if workspace.searchResults.isEmpty && !workspace.searchQuery.isEmpty {
                        searchNoResults
                    }
                }
            }
        }
        .confirmationDialog(
            confirmAction?.title ?? "PDF-Werkzeuge",
            isPresented: Binding(
                get: { confirmAction != nil },
                set: { if !$0 { confirmAction = nil } }
            ),
            titleVisibility: .visible
        ) {
            switch confirmAction {
            case .removeHighlights:
                Button("Alle Markierungen dieser Seite entfernen", role: .destructive) {
                    removeHighlights(record: record)
                    confirmAction = nil
                }
            case .deleteDocument(let document):
                Button("Endgültig löschen", role: .destructive) {
                    delete(document)
                    confirmAction = nil
                }
            case .none:
                EmptyView()
            }
            Button("Abbrechen", role: .cancel) { confirmAction = nil }
        } message: {
            Text(confirmAction?.message ?? "")
        }
    }

    private var searchResultStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SWSpacing.xs) {
                ForEach(Array(workspace.searchResults.enumerated()), id: \.offset) { index, selection in
                    Button {
                        workspace.searchIndex = index
                        workspace.jump(to: selection)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text("Seite \((workspace.pageIndex(for: selection) ?? 0) + 1)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(index == workspace.searchIndex ? Color.accentColor : Color.secondary)
                                Text("Treffer \(index + 1)")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(workspace.snippet(for: selection))
                                .font(SWFont.caption)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, SWSpacing.xs)
                        .padding(.vertical, 5)
                        .frame(width: 220, alignment: .leading)
                        .background(
                            index == workspace.searchIndex ? Color.accentColor.opacity(0.1) : Color.swSurface,
                            in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                                .strokeBorder(index == workspace.searchIndex ? Color.accentColor.opacity(0.4) : Color.swStroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, 6)
        }
        .background(Color.swSurfaceAlt)
    }

    private var searchNoResults: some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "magnifyingglass")
            Text("Keine Treffer für „\(workspace.searchQuery)“")
            Button("Suche beenden") { workspace.clearSearch() }
                .buttonStyle(.link)
        }
        .font(SWFont.caption)
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, 6)
        .swGlass(cornerRadius: SWRadius.pill)
        .padding(.top, SWSpacing.sm)
    }

    // MARK: - Werkzeugleiste

    private func viewerToolbar(record: DocumentRecord) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Button { workspace.previousPage() } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(workspace.pageIndex <= 0)
            .help("Vorherige Seite")

            Button { workspace.nextPage() } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(workspace.pageIndex >= workspace.pageCount - 1)
            .help("Nächste Seite")

            HStack(spacing: 3) {
                TextField("1", text: $goToPageText)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .frame(width: 34)
                    .padding(.vertical, 3)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
                    .onSubmit { goToPage() }
                Text("/ \(workspace.pageCount)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }

            SWToolbarDivider()

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField("Im PDF suchen", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(SWFont.caption)
                    .frame(width: 150)
                    .onSubmit { workspace.search(searchText) }
                if !workspace.searchResults.isEmpty {
                    Text("\(workspace.searchIndex + 1)/\(workspace.searchResults.count)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button { workspace.stepSearch(-1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    Button { workspace.stepSearch(1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    Button { workspace.clearSearch(); searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))

            Spacer(minLength: SWSpacing.xs)

            Button { workspace.zoomOut() } label: { Image(systemName: "minus.magnifyingglass") }
                .buttonStyle(.borderless)
                .help("Verkleinern")
            Text("\(workspace.zoomPercent) %")
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                .frame(width: 36)
                .monospacedDigit()
            Button { workspace.zoomIn() } label: { Image(systemName: "plus.magnifyingglass") }
                .buttonStyle(.borderless)
                .help("Vergrößern")
            Button { workspace.fit() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                .buttonStyle(.borderless)
                .help("An Fenster anpassen")

            SWToolbarDivider()

            Button { workspace.toggleLayout() } label: {
                Image(systemName: workspace.isContinuous ? "rectangle.grid.1x2" : "doc")
            }
            .buttonStyle(.borderless)
            .help(workspace.isContinuous ? "Einzelne Seite" : "Fortlaufend")

            Button {
                addHighlight(record: record)
            } label: {
                Image(systemName: "highlighter")
                    .foregroundStyle(.yellow)
            }
            .buttonStyle(.borderless)
            .help("Markierung auf der aktuellen Seite hinzufügen")

            Button { showEditor = true } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.borderless)
            .help("Dokument bearbeiten")

            Menu {
                Button("Öffnen") { openExternally(record) }
                Button("Im Finder zeigen") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.documentURL(record)])
                }
                Button("Kopie exportieren …") { export(record) }
                if workspace.annotationCount > 0 {
                    Divider()
                    Button("Markierungen dieser Seite entfernen …", role: .destructive) {
                        confirmAction = .removeHighlights
                    }
                }
                Divider()
                Button("Aus Bibliothek löschen …", role: .destructive) {
                    confirmAction = .deleteDocument(record)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, SWSpacing.xs)
        .background(Color.swCanvas)
    }

    // MARK: - Aktionen

    private func loadIfNeeded() {
        guard let record = selectedRecord else {
            workspace.unload()
            return
        }
        let url = store.documentURL(record)
        guard FileManager.default.fileExists(atPath: url.path) else {
            workspace.unload()
            errorText = "Die PDF-Datei wurde im Dokumentordner nicht gefunden."
            showError = true
            return
        }
        workspace.load(url: url)
        goToPageText = "1"
        searchText = ""
        if record.lastOpened == nil {
            DocLibrary.markOpened(record, store: store)
        }
    }

    private func goToPage() {
        guard let number = Int(goToPageText.trimmingCharacters(in: .whitespaces)) else {
            goToPageText = "\(workspace.pageIndex + 1)"
            return
        }
        workspace.goToPage(number - 1)
        goToPageText = "\(workspace.pageIndex + 1)"
    }

    private func importPDFs() {
        let panel = NSOpenPanel()
        panel.title = "PDFs importieren"
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        var lastRecord: DocumentRecord?
        var failures: [String] = []
        for url in panel.urls {
            do {
                lastRecord = try DocLibrary.importFile(url, into: store, category: "Unterricht")
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        if let lastRecord {
            selectedID = lastRecord.id
            app.selectedDocumentID = lastRecord.id
            app.showToast("PDF importiert", symbol: "doc.badge.plus")
        }
        if !failures.isEmpty {
            errorText = failures.joined(separator: "\n")
            showError = true
        }
    }

    private func addHighlight(record: DocumentRecord) {
        let url = store.documentURL(record)
        if workspace.addHighlight(to: url) {
            app.showToast("Markierung gespeichert", symbol: "highlighter")
            store.log("PDF „\(record.title)“ markiert", symbol: "highlighter")
        } else {
            errorText = "Die Markierung konnte nicht gespeichert werden."
            showError = true
        }
    }

    private func removeHighlights(record: DocumentRecord) {
        if workspace.removeHighlights(on: store.documentURL(record)) {
            app.showToast("Markierungen entfernt", symbol: "highlighter")
        }
    }

    private func openExternally(_ record: DocumentRecord) {
        let url = store.documentURL(record)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        DocLibrary.markOpened(record, store: store)
        NSWorkspace.shared.open(url)
    }

    private func export(_ record: DocumentRecord) {
        if DocLibrary.exportCopy(record, store: store) {
            app.showToast("Kopie exportiert", symbol: "square.and.arrow.up")
        }
    }

    private func delete(_ record: DocumentRecord) {
        DocLibrary.deleteFile(for: record, store: store)
        store.delete(id: record.id, from: \.documents)
        store.log("PDF „\(record.title)“ gelöscht", symbol: "trash")
        if selectedID == record.id { selectedID = nil }
        if app.selectedDocumentID == record.id { app.selectedDocumentID = nil }
        workspace.unload()
        app.showToast("PDF gelöscht", symbol: "trash")
    }
}

// MARK: - PDFKit-Brücke

struct PDFKitContainer: NSViewRepresentable {
    let workspace: PDFWorkspace

    func makeNSView(context: Context) -> PDFView {
        workspace.pdfView
    }

    func updateNSView(_ nsView: PDFView, context: Context) {}
}

// MARK: - Seitenleiste

struct PDFSidebar: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @Binding var tab: PDFSidebarTab
    var record: DocumentRecord
    @ObservedObject var workspace: PDFWorkspace
    var onEdit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(PDFSidebarTab.allCases) { item in
                    Image(systemName: item.symbol)
                        .help(item.rawValue)
                        .tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(SWSpacing.sm)

            Divider().opacity(0.4)

            switch tab {
            case .bookmarks:
                PDFBookmarksPanel(record: record, workspace: workspace)
            case .pages:
                PDFPagesPanel(workspace: workspace)
            case .info:
                PDFInfoPanel(record: record, workspace: workspace, onEdit: onEdit)
            }
        }
        .background(Color.swSurface)
    }
}

struct PDFBookmarksPanel: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    var record: DocumentRecord
    @ObservedObject var workspace: PDFWorkspace

    @State private var renameTarget: PDFBookmark?
    @State private var renameText = ""

    private var latest: DocumentRecord {
        store.data.documents.first(where: { $0.id == record.id }) ?? record
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack {
                Text("Lesezeichen")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    addBookmark()
                } label: {
                    Label("Lesezeichen", systemImage: "bookmark.badge.plus")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Aktuelle Seite als Lesezeichen speichern")
            }
            .padding(.horizontal, SWSpacing.sm)
            .padding(.top, SWSpacing.xs)

            if latest.bookmarks.isEmpty {
                Text("Noch keine Lesezeichen.\nDie aktuelle Seite lässt sich oben mit einem Klick merken.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .padding(SWSpacing.sm)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(latest.bookmarks) { bookmark in
                            bookmarkRow(bookmark)
                        }
                    }
                    .padding(.horizontal, SWSpacing.xs)
                    .padding(.vertical, SWSpacing.xxs)
                }
            }
        }
    }

    private func bookmarkRow(_ bookmark: PDFBookmark) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 9))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(bookmark.label)
                    .font(SWFont.secondary)
                    .lineLimit(2)
                Text("Seite \(bookmark.pageIndex + 1)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            workspace.pageIndex == bookmark.pageIndex ? Color.accentColor.opacity(0.1) : Color.clear,
            in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            workspace.goToPage(bookmark.pageIndex)
        }
        .contextMenu {
            Button("Aufschlagen") { workspace.goToPage(bookmark.pageIndex) }
            Button("Umbenennen …") {
                renameText = bookmark.label
                renameTarget = bookmark
            }
            Button("Lesezeichen löschen", role: .destructive) { deleteBookmark(bookmark)             }
        }
        .alert(
            "Lesezeichen umbenennen",
            isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )
        ) {
            TextField("Name", text: $renameText)
            Button("Speichern") { saveBookmarkName() }
            Button("Abbrechen", role: .cancel) { renameTarget = nil }
        } message: {
            Text("Gib dem Lesezeichen einen aussagekräftigen Namen.")
        }
    }

    private func saveBookmarkName() {
        guard let target = renameTarget else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { renameTarget = nil; return }
        var updated = latest
        if let index = updated.bookmarks.firstIndex(where: { $0.id == target.id }) {
            updated.bookmarks[index].label = trimmed
            store.upsert(updated, in: \.documents)
            app.showToast("Lesezeichen umbenannt", symbol: "bookmark.fill")
        }
        renameTarget = nil
    }

    private func addBookmark() {
        let pageIndex = workspace.pageIndex
        var label = workspace.pageString(at: pageIndex)
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty {
            label = "Seite \(pageIndex + 1)"
        } else {
            label = String(label.prefix(42))
        }
        var updated = latest
        updated.bookmarks.append(PDFBookmark(label: label, pageIndex: pageIndex))
        store.upsert(updated, in: \.documents)
        store.log("Lesezeichen in „\(record.title)“ gesetzt", symbol: "bookmark.fill")
        app.showToast("Lesezeichen gespeichert", symbol: "bookmark.fill")
    }

    private func deleteBookmark(_ bookmark: PDFBookmark) {
        var updated = latest
        updated.bookmarks.removeAll { $0.id == bookmark.id }
        store.upsert(updated, in: \.documents)
        app.showToast("Lesezeichen entfernt", symbol: "bookmark.slash")
    }
}

struct PDFPagesPanel: View {
    @ObservedObject var workspace: PDFWorkspace

    private let columns = [GridItem(.adaptive(minimum: 88), spacing: SWSpacing.xs)]

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            Text("\(workspace.pageCount) Seiten")
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                .padding(.horizontal, SWSpacing.sm)
                .padding(.top, SWSpacing.xs)

            ScrollView {
                LazyVGrid(columns: columns, spacing: SWSpacing.xs) {
                    ForEach(0..<max(0, workspace.pageCount), id: \.self) { index in
                        pageCell(index)
                    }
                }
                .padding(SWSpacing.xs)
            }
        }
    }

    @ViewBuilder
    private func pageCell(_ index: Int) -> some View {
        let isCurrent = workspace.pageIndex == index
        Button {
            workspace.goToPage(index)
        } label: {
            VStack(spacing: 3) {
                if let thumbnail = workspace.thumbnail(at: index, size: CGSize(width: 90, height: 120)) {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 104)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(isCurrent ? Color.accentColor : Color.swStroke, lineWidth: isCurrent ? 2 : 1)
                        )
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.swInset)
                        .frame(height: 104)
                }
                Text("\(index + 1)")
                    .font(.system(size: 9, weight: isCurrent ? .bold : .regular))
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}

struct PDFInfoPanel: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    var record: DocumentRecord
    @ObservedObject var workspace: PDFWorkspace
    var onEdit: () -> Void

    private var latest: DocumentRecord {
        store.data.documents.first(where: { $0.id == record.id }) ?? record
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                Text("Dokument")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)

                Text(latest.title)
                    .font(SWFont.bodyStrong)
                    .textSelection(.enabled)

                VStack(alignment: .leading, spacing: 4) {
                    DocInfoRow(label: "Seiten", value: "\(workspace.pageCount)")
                    DocInfoRow(label: "Größe", value: DocLibrary.byteString(latest.byteSize))
                    DocInfoRow(label: "Importiert", value: DateKit.format(latest.importedAt, choice: .ddMMyyyy))
                    DocInfoRow(label: "Fach", value: store.subjectName(latest.subjectID))
                    DocInfoRow(label: "Kategorie", value: latest.category)
                    DocInfoRow(label: "Lesezeichen", value: "\(latest.bookmarks.count)")
                    DocInfoRow(label: "Markierungen", value: "\(workspace.annotationCount) auf dieser Seite")
                }
                .padding(SWSpacing.xs)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))

                if !latest.tags.isEmpty {
                    Text(latest.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }

                Button("Metadaten bearbeiten", action: onEdit)
                    .buttonStyle(SWSecondaryButtonStyle())

                Divider()

                Text("Markierungen")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)

                if workspace.currentHighlights.isEmpty {
                    Text("Auf dieser Seite gibt es keine Markierungen.")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                } else {
                    VStack(spacing: 2) {
                        ForEach(Array(workspace.currentHighlights.enumerated()), id: \.offset) { index, annotation in
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: "highlighter")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.yellow)
                                Text("Markierung \(index + 1) · Seite \(workspace.pageIndex + 1)")
                                    .font(SWFont.tiny)
                                Spacer(minLength: 0)
                                Button {
                                    if workspace.remove(annotation: annotation, from: store.documentURL(latest)) {
                                        store.log("Markierung in „\(latest.title)“ entfernt", symbol: "highlighter")
                                        app.showToast("Markierung entfernt", symbol: "highlighter")
                                    }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Markierung entfernen")
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(Color.swInset, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                }

                Text("Der Textmarker setzt eine Markierung auf der aktuellen Seite und speichert sie in der PDF-Datei.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(SWSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
