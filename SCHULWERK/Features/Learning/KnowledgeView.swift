import SwiftUI
import AppKit

struct KnowledgeArticleEditorRequest: Identifiable {
    let id = UUID()
    var article: KnowledgeArticle
    var isNew: Bool
}

struct KnowledgeCategoryEditorRequest: Identifiable {
    let id = UUID()
    var category: KnowledgeCategory
    var isNew: Bool
}

struct KnowledgeView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selectedCategoryID: UUID?
    @State private var favoritesOnly = false
    @State private var search = ""
    @State private var articleRequest: KnowledgeArticleEditorRequest?
    @State private var categoryRequest: KnowledgeCategoryEditorRequest?
    @State private var deleteArticleTarget: KnowledgeArticle?
    @State private var showDeleteArticle = false
    @State private var deleteCategoryTarget: KnowledgeCategory?
    @State private var showDeleteCategory = false

    private var categories: [KnowledgeCategory] {
        store.data.knowledgeCategories.sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }

    private var articles: [KnowledgeArticle] { store.data.knowledgeArticles }

    private var filteredArticles: [KnowledgeArticle] {
        var items = articles
        if favoritesOnly { items = items.filter(\.isFavorite) }
        if let selectedCategoryID { items = items.filter { $0.categoryID == selectedCategoryID } }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            items = items.filter { article in
                article.title.lowercased().contains(query)
                    || article.body.lowercased().contains(query)
                    || article.tags.joined(separator: " ").lowercased().contains(query)
            }
        }
        return items.sorted { $0.updatedAt > $1.updatedAt }
    }

    private var selectedCategory: KnowledgeCategory? {
        guard let selectedCategoryID else { return nil }
        return categories.first { $0.id == selectedCategoryID }
    }

    private var subtitle: String {
        if let selectedCategory { return "\(selectedCategory.name) · \(filteredArticles.count) Artikel" }
        return "\(articles.count) Artikel · \(categories.count) Kategorien"
    }

    var body: some View {
        VStack(spacing: 0) {
            SWPageHeader(title: "Wissensdatenbank", subtitle: subtitle, symbol: "books.vertical.fill", tint: .green) {
                HStack(spacing: SWSpacing.xs) {
                    Button {
                        openNewCategory()
                    } label: {
                        Label("Kategorie", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())

                    Button {
                        openNewArticle()
                    } label: {
                        Label("Artikel", systemImage: "square.and.pencil")
                    }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.md)

            Divider().opacity(0.5)

            HStack(spacing: 0) {
                categoryPane
                    .frame(width: 212)
                Divider().opacity(0.5)
                articlePane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.swCanvas)
        .sheet(item: $articleRequest) { request in
            KnowledgeArticleEditor(
                request: request,
                categories: categories,
                subjects: store.sortedSubjects,
                accent: store.accentColor,
                onDelete: { id in
                    store.delete(id: id, from: \.knowledgeArticles)
                    app.showToast("Artikel gelöscht", symbol: "trash")
                },
                onSave: { saved in
                    store.upsert(saved, in: \.knowledgeArticles)
                    store.log(request.isNew ? "Wissensartikel angelegt" : "Wissensartikel bearbeitet", symbol: "books.vertical.fill")
                    app.showToast(request.isNew ? "Artikel angelegt" : "Artikel gespeichert")
                }
            )
        }
        .sheet(item: $categoryRequest) { request in
            KnowledgeCategoryEditor(request: request, accent: store.accentColor) { saved in
                store.upsert(saved, in: \.knowledgeCategories)
                app.showToast(request.isNew ? "Kategorie angelegt" : "Kategorie gespeichert")
            }
        }
        .confirmationDialog("Artikel löschen?", isPresented: $showDeleteArticle) {
            Button("Löschen", role: .destructive) {
                if let target = deleteArticleTarget {
                    store.delete(id: target.id, from: \.knowledgeArticles)
                    app.showToast("Artikel gelöscht", symbol: "trash")
                }
                deleteArticleTarget = nil
            }
            Button("Abbrechen", role: .cancel) { deleteArticleTarget = nil }
        } message: {
            Text("„\(deleteArticleTarget?.title ?? "")“ wird dauerhaft entfernt.")
        }
        .confirmationDialog("Kategorie löschen?", isPresented: $showDeleteCategory) {
            Button("Kategorie löschen", role: .destructive) {
                deleteCategory()
            }
            Button("Abbrechen", role: .cancel) { deleteCategoryTarget = nil }
        } message: {
            Text("Die Artikel bleiben erhalten und werden als „Ohne Kategorie“ geführt.")
        }
    }

    // MARK: Kategorien

    private var categoryPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    categoryRow(
                        title: "Alle Artikel",
                        symbol: "tray.full",
                        color: .secondary,
                        count: articles.count,
                        isSelected: selectedCategoryID == nil && !favoritesOnly
                    ) {
                        selectedCategoryID = nil
                        favoritesOnly = false
                    }
                    categoryRow(
                        title: "Favoriten",
                        symbol: "star.fill",
                        color: .yellow,
                        count: articles.filter(\.isFavorite).count,
                        isSelected: favoritesOnly
                    ) {
                        favoritesOnly = true
                        selectedCategoryID = nil
                    }

                    HStack {
                        Text("KATEGORIEN")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button {
                            openNewCategory()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tertiary)
                        .help("Kategorie hinzufügen")
                    }
                    .padding(.top, SWSpacing.md)
                    .padding(.bottom, 3)
                    .padding(.horizontal, SWSpacing.xs)

                    if categories.isEmpty {
                        Text("Noch keine Kategorien. Lege eine an oder übernimm die Vorschläge der Wissensdatenbank.")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, SWSpacing.xs)
                            .padding(.vertical, SWSpacing.xxs)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            seedCategories()
                        } label: {
                            Label("FISI-Kategorien anlegen", systemImage: "wand.and.stars")
                                .font(SWFont.caption)
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        .padding(.horizontal, SWSpacing.xs)
                        .padding(.top, 2)
                    }

                    ForEach(categories) { category in
                        categoryRow(
                            title: category.name,
                            symbol: category.symbol,
                            color: Color(hex: category.colorHex),
                            count: articles.filter { $0.categoryID == category.id }.count,
                            isSelected: selectedCategoryID == category.id && !favoritesOnly
                        ) {
                            selectedCategoryID = category.id
                            favoritesOnly = false
                        }
                        .contextMenu {
                            Button("Bearbeiten …") {
                                categoryRequest = KnowledgeCategoryEditorRequest(category: category, isNew: false)
                            }
                            Button("Nach oben") { moveCategory(category, offset: -1) }
                            Button("Nach unten") { moveCategory(category, offset: 1) }
                            Divider()
                            Button("Löschen", role: .destructive) {
                                deleteCategoryTarget = category
                                showDeleteCategory = true
                            }
                        }
                    }

                    let unfiled = articles.filter { $0.categoryID == nil }.count
                    if unfiled > 0 {
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: "questionmark.folder")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                            Text("Ohne Kategorie")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(unfiled)")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, SWSpacing.xs)
                        .padding(.vertical, 4)
                    }
                }
                .padding(SWSpacing.sm)
            }
        }
        .background(Color.swSurface)
    }

    private func categoryRow(title: String, symbol: String, color: Color, count: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 14)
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

    // MARK: Artikel

    private var articlePane: some View {
        VStack(spacing: 0) {
            HStack(spacing: SWSpacing.sm) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("Wissen durchsuchen", text: $search)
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
                .frame(maxWidth: 320)

                SWFilterChip(title: "Favoriten", isSelected: favoritesOnly) {
                    favoritesOnly.toggle()
                    if favoritesOnly { selectedCategoryID = nil }
                }

                Spacer()

                if let selectedCategory {
                    HStack(spacing: 4) {
                        Image(systemName: selectedCategory.symbol)
                        Text(selectedCategory.name)
                    }
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(SWSpacing.sm)

            Divider().opacity(0.4)

            if filteredArticles.isEmpty {
                emptyArticles
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: SWSpacing.sm) {
                        ForEach(filteredArticles) { article in
                            articleCard(article)
                        }
                    }
                    .padding(SWSpacing.sm)
                }
            }

            Divider().opacity(0.4)
            HStack {
                Text("\(filteredArticles.count) von \(articles.count) Artikeln")
                Spacer()
                Text("Markdown wird unterstützt")
            }
            .font(SWFont.tiny)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, SWSpacing.sm)
            .padding(.vertical, 4)
        }
        .background(Color.swCanvas)
    }

    private var emptyArticles: some View {
        VStack(spacing: SWSpacing.sm) {
            Image(systemName: "books.vertical")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text(articles.isEmpty ? "Wissensdatenbank aufbauen" : "Keine Artikel gefunden")
                .font(SWFont.bodyStrong)
            Text(articles.isEmpty
                 ? "Halte Netzwerktechnik, Linux, IT-Sicherheit und Prüfungswissen als eigene Erklärungen fest."
                 : "Passe Suche oder Kategorie an.")
                .font(SWFont.secondary)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button("Artikel schreiben") { openNewArticle() }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .padding(.top, 2)
            if categories.isEmpty {
                Button("Kategorien aus dem FISI-Katalog anlegen") { seedCategories() }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }
            suggestedTopics
                .padding(.top, SWSpacing.sm)
        }
        .frame(maxWidth: .infinity)
        .padding(SWSpacing.xl)
    }

    private var suggestedTopics: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Typische Themen")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 4)], alignment: .leading, spacing: 4) {
                ForEach(["Subnetting", "VLAN", "DNS", "DHCP", "Active Directory", "Linux", "Firewalls", "RAID", "OSI-Modell", "Projektmanagement"], id: \.self) { topic in
                    Text(topic)
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.swSurfaceAlt, in: Capsule())
                }
            }
            .frame(maxWidth: 460)
        }
    }

    private func articleCard(_ article: KnowledgeArticle) -> some View {
        let category = categories.first { $0.id == article.categoryID }
        let color = category.map { Color(hex: $0.colorHex) } ?? Color.secondary
        return VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(alignment: .top, spacing: SWSpacing.xs) {
                ZStack {
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .fill(color.opacity(0.12))
                    Image(systemName: category?.symbol ?? "book.closed")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(color)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(article.title.isEmpty ? "Ohne Titel" : article.title)
                        .font(SWFont.bodyStrong)
                        .lineLimit(1)
                    Text(preview(of: article.body))
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: SWSpacing.xs)

                Button {
                    var copy = article
                    copy.isFavorite.toggle()
                    store.upsert(copy, in: \.knowledgeArticles)
                } label: {
                    Image(systemName: article.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 12))
                        .foregroundStyle(article.isFavorite ? Color.yellow : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(article.isFavorite ? "Favorit entfernen" : "Als Favorit markieren")

                Menu {
                    Button("Bearbeiten …") {
                        articleRequest = KnowledgeArticleEditorRequest(article: article, isNew: false)
                    }
                    Button("Duplizieren") {
                        var copy = article
                        copy.id = UUID()
                        copy.title += " Kopie"
                        copy.createdAt = Date()
                        copy.updatedAt = Date()
                        store.upsert(copy, in: \.knowledgeArticles)
                    }
                    Divider()
                    Button("Löschen", role: .destructive) {
                        deleteArticleTarget = article
                        showDeleteArticle = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }

            HStack(spacing: SWSpacing.xs) {
                if let category {
                    SWBadge(text: category.name, tint: color)
                }
                if let subjectID = article.subjectID {
                    SWBadge(text: store.subjectName(subjectID), tint: store.subjectColor(subjectID))
                }
                ForEach(article.tags.prefix(3), id: \.self) { tag in
                    SWTag(text: tag)
                }
                Spacer()
                Text(DateKit.relativeShort(article.updatedAt))
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(SWSpacing.sm)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
        .contentShape(Rectangle())
        .onTapGesture {
            articleRequest = KnowledgeArticleEditorRequest(article: article, isNew: false)
        }
    }

    private func preview(of body: String) -> String {
        let plain = body
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "|", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? "Noch kein Inhalt" : String(plain.prefix(180))
    }

    // MARK: Aktionen

    private func openNewArticle() {
        var article = KnowledgeArticle(title: "")
        article.categoryID = selectedCategoryID
        article.subjectID = app.selectedSubjectID
        articleRequest = KnowledgeArticleEditorRequest(article: article, isNew: true)
    }

    private func openNewCategory() {
        var category = KnowledgeCategory(name: "")
        category.symbol = "book.closed"
        category.colorHex = SubjectPalette.next(for: categories.count)
        category.sortIndex = categories.count
        categoryRequest = KnowledgeCategoryEditorRequest(category: category, isNew: true)
    }

    private func seedCategories() {
        let suggested = DefaultCatalog.makeKnowledgeCategories()
        var merged = store.data.knowledgeCategories
        let existingNames = Set(merged.map { $0.name.lowercased() })
        for category in suggested where !existingNames.contains(category.name.lowercased()) {
            merged.append(category)
        }
        store.update { $0.knowledgeCategories = merged }
        app.showToast("Kategorien angelegt")
    }

    private func moveCategory(_ category: KnowledgeCategory, offset: Int) {
        var sorted = categories
        guard let index = sorted.firstIndex(where: { $0.id == category.id }) else { return }
        let destination = index + offset
        guard sorted.indices.contains(destination) else { return }
        sorted.swapAt(index, destination)
        for position in sorted.indices {
            sorted[position].sortIndex = position
        }
        store.update { $0.knowledgeCategories = sorted }
    }

    private func deleteCategory() {
        guard let target = deleteCategoryTarget else { return }
        store.update { data in
            for index in data.knowledgeArticles.indices where data.knowledgeArticles[index].categoryID == target.id {
                data.knowledgeArticles[index].categoryID = nil
            }
            data.knowledgeCategories.removeAll { $0.id == target.id }
        }
        if selectedCategoryID == target.id { selectedCategoryID = nil }
        deleteCategoryTarget = nil
        app.showToast("Kategorie gelöscht", symbol: "trash")
    }
}

// MARK: - Artikel-Editor

struct KnowledgeArticleEditor: View {
    @Environment(\.dismiss) private var dismiss

    let request: KnowledgeArticleEditorRequest
    let categories: [KnowledgeCategory]
    let subjects: [Subject]
    var accent: Color
    var onDelete: (UUID) -> Void
    var onSave: (KnowledgeArticle) -> Void

    @State private var draft: KnowledgeArticle
    @State private var mode: NotesEditorMode = .write
    @State private var showDelete = false

    init(request: KnowledgeArticleEditorRequest, categories: [KnowledgeCategory], subjects: [Subject], accent: Color, onDelete: @escaping (UUID) -> Void, onSave: @escaping (KnowledgeArticle) -> Void) {
        self.request = request
        self.categories = categories
        self.subjects = subjects
        self.accent = accent
        self.onDelete = onDelete
        self.onSave = onSave
        _draft = State(initialValue: request.article)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(request.isNew ? "Neuer Artikel" : "Artikel bearbeiten", systemImage: "books.vertical.fill")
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
                .keyboardShortcut(.cancelAction)
            }
            .padding(SWSpacing.lg)

            Divider().opacity(0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    TextField("Titel des Artikels", text: $draft.title)
                        .textFieldStyle(.plain)
                        .font(.system(size: 20, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))

                    HStack(spacing: SWSpacing.md) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Kategorie").font(SWFont.caption).foregroundStyle(.secondary)
                            Picker("", selection: $draft.categoryID) {
                                Text("Ohne Kategorie").tag(UUID?.none)
                                ForEach(categories) { category in
                                    Text(category.name).tag(UUID?.some(category.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 210)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Fach").font(SWFont.caption).foregroundStyle(.secondary)
                            Picker("", selection: $draft.subjectID) {
                                Text("Kein Fach").tag(UUID?.none)
                                ForEach(subjects) { subject in
                                    Text(subject.name).tag(UUID?.some(subject.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 210)
                        }
                        Spacer()
                        Toggle("Favorit", isOn: $draft.isFavorite)
                            .toggleStyle(.checkbox)
                            .font(SWFont.caption)
                    }

                    NotesTextField(label: "Tags", text: tagsBinding, placeholder: "z. B. subnetting, prüfung", width: 44)

                    HStack {
                        Picker("", selection: $mode) {
                            ForEach(NotesEditorMode.allCases) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                        Spacer()
                        Text("Markdown: # Titel · - Liste · - [ ] Aufgabe · ``` Code · | Tabelle |")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    if mode == .write {
                        TextEditor(text: $draft.body)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(minHeight: 300)
                            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
                    } else {
                        ScrollView {
                            NotesMarkdownView(text: draft.body)
                                .padding(SWSpacing.md)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 300)
                        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
                    }
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.5)

            HStack {
                if !request.isNew {
                    Button("Löschen", role: .destructive) { showDelete = true }
                        .buttonStyle(SWSecondaryButtonStyle())
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button(request.isNew ? "Anlegen" : "Speichern") {
                    save()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: accent))
                .keyboardShortcut(.defaultAction)
                .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(SWSpacing.md)
        }
        .frame(width: 780, height: 690)
        .background(Color.swCanvas)
        .confirmationDialog("Artikel löschen?", isPresented: $showDelete) {
            Button("Löschen", role: .destructive) {
                onDelete(draft.id)
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Artikel wird dauerhaft entfernt.")
        }
    }

    private var tagsBinding: Binding<String> {
        Binding(
            get: { draft.tags.joined(separator: ", ") },
            set: { value in
                draft.tags = value
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        )
    }

    private func save() {
        var saved = draft
        saved.title = saved.title.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.updatedAt = Date()
        if request.isNew { saved.createdAt = Date() }
        onSave(saved)
        dismiss()
    }
}

// MARK: - Kategorie-Editor

struct KnowledgeCategoryEditor: View {
    @Environment(\.dismiss) private var dismiss

    let request: KnowledgeCategoryEditorRequest
    var accent: Color
    var onSave: (KnowledgeCategory) -> Void

    @State private var draft: KnowledgeCategory

    private let symbols = [
        "book.closed", "network", "globe", "square.grid.3x3", "arrow.triangle.branch",
        "server.rack", "terminal", "desktopcomputer", "lock.shield", "cloud",
        "cylinder.split.1x2", "bolt", "building.columns", "cpu", "externaldrive",
        "wifi.router", "shield.lefthalf.filled", "ticket", "chart.gantt", "person.3.sequence",
        "questionmark.folder", "graduationcap", "text.book.closed", "memorychip"
    ]

    init(request: KnowledgeCategoryEditorRequest, accent: Color, onSave: @escaping (KnowledgeCategory) -> Void) {
        self.request = request
        self.accent = accent
        self.onSave = onSave
        _draft = State(initialValue: request.category)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Label(request.isNew ? "Neue Kategorie" : "Kategorie bearbeiten", systemImage: "folder.badge.gearshape")
                .font(SWFont.sectionTitle)

            NotesTextField(label: "Name", text: $draft.name, placeholder: "z. B. Netzwerktechnik", width: 60)

            VStack(alignment: .leading, spacing: 4) {
                Text("Symbol").font(SWFont.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 30), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(symbols, id: \.self) { symbol in
                        Button {
                            draft.symbol = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 28, height: 28)
                                .foregroundStyle(draft.symbol == symbol ? Color.white : Color.primary)
                                .background(draft.symbol == symbol ? Color(hex: draft.colorHex) : Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Farbe").font(SWFont.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(SubjectPalette.colors, id: \.self) { hex in
                        Button {
                            draft.colorHex = hex
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 20, height: 20)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(draft.colorHex == hex ? 0.6 : 0), lineWidth: 2)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                Button(request.isNew ? "Anlegen" : "Speichern") {
                    var saved = draft
                    saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(saved)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: accent))
                .keyboardShortcut(.defaultAction)
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(SWSpacing.xl)
        .frame(width: 440)
        .background(Color.swCanvas)
    }
}
