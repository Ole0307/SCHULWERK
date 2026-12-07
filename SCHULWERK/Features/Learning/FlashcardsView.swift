import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FlashcardsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var sheet: FlashcardSheet?
    @State private var search = ""

    private enum FlashcardSheet: Identifiable {
        case newDeck
        case editDeck(FlashcardDeck)
        case detail(FlashcardDeck)

        var id: String {
            switch self {
            case .newDeck: return "new"
            case .editDeck(let deck): return "edit-\(deck.id)"
            case .detail(let deck): return "detail-\(deck.id)"
            }
        }
    }

    private var decks: [FlashcardDeck] {
        let all = store.data.decks.sorted { $0.createdAt > $1.createdAt }
        let term = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty else { return all }
        return all.filter { deck in
            deck.name.lowercased().contains(term)
                || store.subjectName(deck.subjectID).lowercased().contains(term)
                || deck.cards.contains { $0.front.lowercased().contains(term) || $0.back.lowercased().contains(term) }
        }
    }

    private var totalCards: Int { store.data.decks.reduce(0) { $0 + $1.cards.count } }
    private var newCards: Int { store.data.decks.reduce(0) { $0 + $1.cards.filter(\.isNew).count } }

    var body: some View {
        SWPage(
            title: "Karteikarten",
            subtitle: "Wissen wiederholen mit Spaced Repetition",
            symbol: "rectangle.on.rectangle.angled",
            tint: .orange
        ) {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                statsRow
                searchRow

                if store.data.decks.isEmpty {
                    SWCard {
                        SWEmptyState(
                            symbol: "rectangle.on.rectangle.angled",
                            title: "Noch keine Karteikarten",
                            message: "Lege ein Kartendeck an und wiederhole die Karten nach dem SM-2-Prinzip – genau dann, wenn du sie zu vergessen drohst.",
                            actionTitle: "Erstes Deck anlegen"
                        ) {
                            sheet = .newDeck
                        }
                    }
                } else if decks.isEmpty {
                    SWCard {
                        SWEmptyState(symbol: "magnifyingglass", title: "Kein Deck gefunden", message: "Für „\(search)“ gibt es keine Treffer.")
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: SWSpacing.md)], spacing: SWSpacing.md) {
                        ForEach(decks) { deck in
                            deckCard(deck)
                        }
                        addDeckTile
                    }
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet)
                .environment(store)
                .environment(app)
        }
    }

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Decks",
                value: "\(store.data.decks.count)",
                note: "\(totalCards) Karten gesamt",
                symbol: "rectangle.stack",
                tint: .orange
            )
            SWStatTile(
                label: "Heute fällig",
                value: "\(store.dueFlashcards)",
                note: store.dueFlashcards > 0 ? "Jetzt wiederholen" : "Alles wiederholt",
                symbol: "bell.badge",
                tint: store.dueFlashcards > 0 ? .red : .green
            )
            SWStatTile(
                label: "Neue Karten",
                value: "\(newCards)",
                note: "Noch nie gesehen",
                symbol: "sparkles",
                tint: .blue
            )
            SWStatTile(
                label: "Fortschritt",
                value: "\(Int((store.averageDeckProgress * 100).rounded())) %",
                note: "Durchschnitt aller Decks",
                symbol: "chart.line.uptrend.xyaxis",
                tint: .purple
            )
        }
    }

    private var searchRow: some View {
        HStack(spacing: SWSpacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Decks und Karten durchsuchen", text: $search)
                    .textFieldStyle(.plain)
                    .font(SWFont.body)
                if !search.isEmpty {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: 300)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))

            Spacer()

            Button {
                sheet = .newDeck
            } label: {
                Label("Neues Deck", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    private func deckCard(_ deck: FlashcardDeck) -> some View {
        let due = FlashcardEngine.dueCount(deck.cards)
        let color = store.subjectColor(deck.subjectID)
        return VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack {
                HStack(spacing: 4) {
                    Circle().fill(color).frame(width: 7, height: 7)
                    Text(store.subjectName(deck.subjectID))
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if due > 0 {
                    SWBadge(text: "\(due) fällig", tint: .red, filled: true)
                } else if !deck.cards.isEmpty {
                    SWBadge(text: "Aktuell", tint: .green)
                }
            }

            Text(deck.name)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
                .frame(minHeight: 36, alignment: .topLeading)

            HStack(spacing: SWSpacing.sm) {
                SWRing(
                    progress: deck.progress,
                    tint: color,
                    lineWidth: 5,
                    label: "\(Int((deck.progress * 100).rounded()))%"
                )
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(deck.cards.count) Karten")
                        .font(SWFont.caption)
                    Text("\(deck.cards.filter(\.isNew).count) neu · \(deck.cards.filter { !$0.isNew }.count) gelernt")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            SWProgressBar(value: deck.progress, tint: color, height: 4)

            HStack(spacing: SWSpacing.xs) {
                Button {
                    sheet = .detail(deck)
                } label: {
                    Label("Öffnen", systemImage: "rectangle.stack")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                if due > 0 {
                    Button {
                        sheet = .detail(deck)
                    } label: {
                        Label("Lernen", systemImage: "play.fill")
                    }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                }
                Spacer()
                Menu {
                    Button("Deck bearbeiten") { sheet = .editDeck(deck) }
                    Button("Karten verwalten") { sheet = .detail(deck) }
                    Divider()
                    Button("Deck löschen", role: .destructive) { deleteDeck(deck) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 26)
            }
        }
        .padding(SWSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous).strokeBorder(Color.swStroke))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        .contextMenu {
            Button("Deck bearbeiten") { sheet = .editDeck(deck) }
            Button("Karten verwalten") { sheet = .detail(deck) }
            Divider()
            Button("Deck löschen", role: .destructive) { deleteDeck(deck) }
        }
    }

    private var addDeckTile: some View {
        Button {
            sheet = .newDeck
        } label: {
            VStack(spacing: SWSpacing.xs) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(.secondary)
                Text("Neues Deck")
                    .font(SWFont.body)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 168)
            .background(Color.swSurface.opacity(0.45), in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                    .strokeBorder(Color.swStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: FlashcardSheet) -> some View {
        switch sheet {
        case .newDeck:
            FlashcardDeckEditor(deck: nil) { deck in
                store.upsert(deck, in: \.decks)
                store.log("Kartendeck „\(deck.name)“ angelegt", symbol: "rectangle.stack.badge.plus")
                app.showToast("Deck angelegt")
            }
        case .editDeck(let deck):
            FlashcardDeckEditor(deck: deck) { updated in
                store.upsert(updated, in: \.decks)
                app.showToast("Deck gespeichert")
            }
        case .detail(let deck):
            FlashcardDeckDetailSheet(deckID: deck.id, startStudying: false)
        }
    }

    private func deleteDeck(_ deck: FlashcardDeck) {
        store.delete(id: deck.id, from: \.decks)
        store.log("Kartendeck „\(deck.name)“ gelöscht", symbol: "trash")
        app.showToast("Deck gelöscht")
    }
}

// MARK: - Deck-Editor

private struct FlashcardDeckEditor: View {
    let deck: FlashcardDeck?
    let onSave: (FlashcardDeck) -> Void

    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var subjectID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text(deck == nil ? "Neues Kartendeck" : "Deck bearbeiten")
                .font(SWFont.sectionTitle)

            HStack(spacing: SWSpacing.md) {
                Text("Name")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                TextField("z. B. Netzwerktechnik", text: $name)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack(spacing: SWSpacing.md) {
                Text("Fach")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                Picker("", selection: $subjectID) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260)
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    var result = deck ?? FlashcardDeck(name: name)
                    result.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    result.subjectID = subjectID
                    onSave(result)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, SWSpacing.xs)
        }
        .padding(SWSpacing.lg)
        .frame(width: 460)
        .background(Color.swCanvas)
        .onAppear {
            if let deck {
                name = deck.name
                subjectID = deck.subjectID
            }
        }
    }
}

// MARK: - Deck-Detail

private struct FlashcardDeckDetailSheet: View {
    let deckID: UUID
    var startStudying: Bool = false

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var cardEditor: FlashcardCardEditorContext?
    @State private var showStudy = false
    @State private var studyAll = false
    @State private var search = ""

    private var deck: FlashcardDeck? {
        store.data.decks.first { $0.id == deckID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            if let deck {
                header(deck)
                Divider().opacity(0.5)
                toolbar(deck)
                if deck.cards.isEmpty {
                    SWEmptyState(
                        symbol: "rectangle.on.rectangle",
                        title: "Noch keine Karten",
                        message: "Erstelle die erste Karte mit Frage und Antwort.",
                        actionTitle: "Karte hinzufügen"
                    ) {
                        cardEditor = FlashcardCardEditorContext(deckID: deckID, card: nil)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    cardList(deck)
                }
            } else {
                SWEmptyState(symbol: "questionmark.folder", title: "Deck nicht gefunden", message: "Das Deck wurde gelöscht.")
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 700, height: 620)
        .background(Color.swCanvas)
        .sheet(item: $cardEditor) { context in
            FlashcardCardEditor(deckID: context.deckID, card: context.card, onSave: { card in
                saveCard(card)
            })
            .environment(store)
            .environment(app)
        }
        .sheet(isPresented: $showStudy) {
            if let deck {
                FlashcardStudyView(deckID: deck.id, onlyDue: !studyAll)
                    .environment(store)
                    .environment(app)
            }
        }
        .onAppear {
            if startStudying && deck?.dueCards.isEmpty == false {
                showStudy = true
            }
        }
    }

    private func header(_ deck: FlashcardDeck) -> some View {
        HStack(alignment: .top, spacing: SWSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: SWSpacing.xs) {
                    SWBadge(text: store.subjectCode(deck.subjectID), tint: store.subjectColor(deck.subjectID), filled: true)
                    if FlashcardEngine.dueCount(deck.cards) > 0 {
                        SWBadge(text: "\(FlashcardEngine.dueCount(deck.cards)) fällig", tint: .red, symbol: "bell.fill")
                    }
                }
                Text(deck.name)
                    .font(SWFont.pageTitle)
                Text("\(deck.cards.count) Karten · \(deck.cards.filter(\.isNew).count) neu")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                SWRing(
                    progress: deck.progress,
                    tint: store.subjectColor(deck.subjectID),
                    lineWidth: 7,
                    label: "\(Int((deck.progress * 100).rounded()))%"
                )
                .frame(width: 62, height: 62)
            }
        }
    }

    private func toolbar(_ deck: FlashcardDeck) -> some View {
        HStack(spacing: SWSpacing.xs) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField("Karten durchsuchen", text: $search)
                    .textFieldStyle(.plain)
                    .font(SWFont.body)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: 210)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            Spacer()

            Button {
                cardEditor = FlashcardCardEditorContext(deckID: deckID, card: nil)
            } label: {
                Label("Karte", systemImage: "plus")
            }
            .buttonStyle(SWSecondaryButtonStyle())

            if FlashcardEngine.dueCount(deck.cards) > 0 || !deck.cards.isEmpty {
                Menu {
                    Button("Fällige Karten lernen") {
                        studyAll = false
                        showStudy = true
                    }
                    Button("Alle Karten lernen") {
                        studyAll = true
                        showStudy = true
                    }
                } label: {
                    Label("Lernen", systemImage: "play.fill")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
            }
        }
    }

    private func cardList(_ deck: FlashcardDeck) -> some View {
        let term = search.trimmingCharacters(in: .whitespaces).lowercased()
        let cards = term.isEmpty ? deck.cards : deck.cards.filter {
            $0.front.lowercased().contains(term) || $0.back.lowercased().contains(term)
        }
        return ScrollView {
            VStack(spacing: SWSpacing.xxs) {
                ForEach(cards) { card in
                    FlashcardRow(card: card, accent: store.subjectColor(deck.subjectID))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            cardEditor = FlashcardCardEditorContext(deckID: deckID, card: card)
                        }
                        .contextMenu {
                            Button("Bearbeiten") { cardEditor = FlashcardCardEditorContext(deckID: deckID, card: card) }
                            Button("Jetzt wiederholen") { markDueNow(card) }
                            Divider()
                            Button("Karte löschen", role: .destructive) { deleteCard(card) }
                        }
                }
            }
        }
    }

    private func saveCard(_ card: Flashcard) {
        guard var deck = store.data.decks.first(where: { $0.id == deckID }) else { return }
        if let index = deck.cards.firstIndex(where: { $0.id == card.id }) {
            deck.cards[index] = card
        } else {
            deck.cards.append(card)
        }
        store.upsert(deck, in: \.decks)
        app.showToast("Karte gespeichert")
    }

    private func deleteCard(_ card: Flashcard) {
        guard var deck = store.data.decks.first(where: { $0.id == deckID }) else { return }
        deck.cards.removeAll { $0.id == card.id }
        store.upsert(deck, in: \.decks)
        store.log("Karteikarte gelöscht", symbol: "trash")
    }

    private func markDueNow(_ card: Flashcard) {
        guard var deck = store.data.decks.first(where: { $0.id == deckID }),
              let index = deck.cards.firstIndex(where: { $0.id == card.id }) else { return }
        deck.cards[index].dueDate = Date()
        store.upsert(deck, in: \.decks)
        app.showToast("Karte ist jetzt fällig")
    }
}

private struct FlashcardCardEditorContext: Identifiable {
    let id = UUID()
    let deckID: UUID
    let card: Flashcard?
}

private struct FlashcardRow: View {
    let card: Flashcard
    let accent: Color

    var body: some View {
        HStack(spacing: SWSpacing.sm) {
            RoundedRectangle(cornerRadius: 2)
                .fill(accent.opacity(card.isNew ? 0.4 : 0.9))
                .frame(width: 3, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.front)
                    .font(SWFont.body)
                    .lineLimit(1)
                Text(card.back)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if card.isNew {
                SWBadge(text: "Neu", tint: .blue)
            } else if card.dueDate <= Date() {
                SWBadge(text: "Fällig", tint: .red)
            } else {
                Text(card.dueDate <= Date() ? "jetzt" : DateKit.format(card.dueDate, choice: .ddMMyy))
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, 5)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
    }
}

// MARK: - Karten-Editor

private struct FlashcardCardEditor: View {
    let deckID: UUID
    let card: Flashcard?
    let onSave: (Flashcard) -> Void

    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var front = ""
    @State private var back = ""
    @State private var imageName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            Text(card == nil ? "Neue Karte" : "Karte bearbeiten")
                .font(SWFont.sectionTitle)

            Text("Vorderseite (Frage)")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $front)
                .font(SWFont.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 74)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            Text("Rückseite (Antwort)")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $back)
                .font(SWFont.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 100)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            if let imageName, let image = loadImage(imageName) {
                HStack(spacing: SWSpacing.sm) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 160, maxHeight: 90)
                        .clipShape(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    Button("Bild entfernen") { self.imageName = nil }
                        .buttonStyle(.link)
                        .font(SWFont.caption)
                    Spacer()
                }
            }

            HStack(spacing: SWSpacing.xs) {
                Button {
                    chooseImage()
                } label: {
                    Label(imageName == nil ? "Bild anhängen" : "Bild ersetzen", systemImage: "photo.badge.plus")
                }
                .buttonStyle(SWSecondaryButtonStyle())
                Spacer()
            }

            if let card, !card.isNew {
                HStack(spacing: SWSpacing.sm) {
                    SWStatTile(label: "Intervall", value: FlashcardEngine.intervalLabel(card.intervalDays), note: nil, symbol: "clock", tint: .teal)
                    SWStatTile(label: "Wiederholungen", value: "\(card.repetitions)", note: "Fehler: \(card.lapses)", symbol: "arrow.clockwise", tint: .purple)
                    SWStatTile(label: "Leichtigkeit", value: String(format: "%.2f", card.easeFactor), note: "SM-2", symbol: "gauge", tint: .orange)
                }
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    var result = card ?? Flashcard(front: front, back: back)
                    result.front = front.trimmingCharacters(in: .whitespacesAndNewlines)
                    result.back = back.trimmingCharacters(in: .whitespacesAndNewlines)
                    result.imageName = imageName
                    onSave(result)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                .disabled(front.trimmingCharacters(in: .whitespaces).isEmpty || back.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 2)
        }
        .padding(SWSpacing.lg)
        .frame(width: 540)
        .background(Color.swCanvas)
        .onAppear {
            if let card {
                front = card.front
                back = card.back
                imageName = card.imageName
            }
        }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.title = "Bild für Karteikarte auswählen"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let raw = try Data(contentsOf: url)
            let fileName = "card-\(UUID().uuidString).\(url.pathExtension.isEmpty ? "png" : url.pathExtension)"
            try raw.write(to: store.attachmentsDirectory.appendingPathComponent(fileName), options: .atomic)
            imageName = fileName
        } catch {
            store.errorMessage = "Das Bild konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    private func loadImage(_ name: String) -> NSImage? {
        NSImage(contentsOf: store.attachmentsDirectory.appendingPathComponent(name))
    }
}

// MARK: - Lernen

private struct FlashcardStudyView: View {
    let deckID: UUID
    let onlyDue: Bool

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [UUID] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var started = false
    @State private var finished = false
    @State private var ratings = 0
    @State private var againCount = 0
    @State private var hardCount = 0
    @State private var goodCount = 0
    @State private var easyCount = 0
    @State private var didLogSession = false

    private var deck: FlashcardDeck? {
        store.data.decks.first { $0.id == deckID }
    }

    private var currentCard: Flashcard? {
        guard let deck, queue.indices.contains(index) else { return nil }
        return deck.cards.first { $0.id == queue[index] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            header
            Divider().opacity(0.5)
            if finished && ratings == 0 {
                SWEmptyState(
                    symbol: "checkmark.seal",
                    title: "Keine Karten fällig",
                    message: "Alle Karten dieses Decks sind für später geplant. Du kannst im Deck alle Karten lernen, um jetzt zu üben.",
                    actionTitle: "Schließen"
                ) {
                    dismiss()
                }
                .frame(maxHeight: .infinity)
            } else if finished {
                summary
            } else if let card = currentCard {
                cardView(card)
            } else {
                SWEmptyState(symbol: "checkmark.seal", title: "Nichts zu wiederholen", message: "Dieses Deck hat aktuell keine fälligen Karten.")
                Spacer()
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 660, height: 600)
        .background(Color.swCanvas)
        .onAppear { startIfNeeded() }
        .onKeyPress(.space) {
            guard !revealed, currentCard != nil, !finished else { return .ignored }
            withAnimation(.easeOut(duration: 0.18)) { revealed = true }
            return .handled
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: SWSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(deck?.name ?? "Karteikarten")
                    .font(SWFont.sectionTitle)
                Text(onlyDue ? "Fällige Karten" : "Alle Karten")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !finished && !queue.isEmpty {
                Text("\(min(index + 1, queue.count)) / \(queue.count)")
                    .font(SWFont.number)
                    .foregroundStyle(.secondary)
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.swInset, in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
    }

    @ViewBuilder
    private func cardView(_ card: Flashcard) -> some View {
        if !queue.isEmpty {
            SWProgressBar(value: Double(index) / Double(max(1, queue.count)), tint: store.subjectColor(deck?.subjectID), height: 4)
        }

        ScrollView {
            VStack(spacing: SWSpacing.md) {
                Text(card.front)
                    .font(.system(size: 22, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, SWSpacing.lg)

                if let imageName = card.imageName, let image = NSImage(contentsOf: store.attachmentsDirectory.appendingPathComponent(imageName)) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 150)
                        .clipShape(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
                }

                if revealed {
                    Divider().padding(.horizontal, SWSpacing.xl)
                    Text(card.back)
                        .font(.system(size: 15))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, SWSpacing.md)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(SWSpacing.lg)
        }
        .frame(maxHeight: .infinity)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous).strokeBorder(Color.swStroke))

        if revealed {
            ratingRow(card)
        } else {
            HStack {
                Spacer()
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { revealed = true }
                } label: {
                    Label("Antwort zeigen", systemImage: "eye")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                Spacer()
            }
            Text("Leertaste zum Aufdecken")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
    }

    private func ratingRow(_ card: Flashcard) -> some View {
        HStack(spacing: SWSpacing.xs) {
            ratingButton("Nochmal", quality: 1, tint: .red, card: card)
            ratingButton("Schwer", quality: 3, tint: .orange, card: card)
            ratingButton("Gut", quality: 4, tint: .green, card: card)
            ratingButton("Leicht", quality: 5, tint: .teal, card: card)
        }
    }

    private func ratingButton(_ title: String, quality: Int, tint: Color, card: Flashcard) -> some View {
        let interval = FlashcardEngine.review(card: card, quality: quality).intervalDays
        return Button {
            rate(quality)
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(SWFont.bodyStrong)
                Text(FlashcardEngine.intervalLabel(interval))
                    .font(SWFont.tiny)
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .foregroundStyle(.white)
            .background(tint, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var summary: some View {
        VStack(spacing: SWSpacing.md) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 40))
                .foregroundStyle(.green)
            Text("Sitzung abgeschlossen")
                .font(SWFont.pageTitle)
            Text("Du hast \(ratings) Karten wiederholt.")
                .font(SWFont.body)
                .foregroundStyle(.secondary)
            HStack(spacing: SWSpacing.sm) {
                summaryTile("Nochmal", againCount, .red)
                summaryTile("Schwer", hardCount, .orange)
                summaryTile("Gut", goodCount, .green)
                summaryTile("Leicht", easyCount, .teal)
            }
            .frame(maxWidth: 480)
            Text("Die nächsten Wiederholungen richten sich nach dem SM-2-Algorithmus.")
                .font(SWFont.caption)
                .foregroundStyle(.tertiary)
            Button("Fertig") { dismiss() }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                .padding(.top, SWSpacing.xs)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func summaryTile(_ label: String, _ count: Int, _ tint: Color) -> some View {
        VStack(spacing: 1) {
            Text("\(count)")
                .font(SWFont.bigNumber)
                .foregroundStyle(tint)
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(SWSpacing.sm)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
    }

    private func startIfNeeded() {
        guard !started, let deck else { return }
        started = true
        let pool = onlyDue ? deck.dueCards : deck.cards
        queue = pool.shuffled().map(\.id)
        if queue.isEmpty {
            finished = true
        }
    }

    private func rate(_ quality: Int) {
        guard let card = currentCard, var deck = store.data.decks.first(where: { $0.id == deckID }) else { return }
        let updated = FlashcardEngine.review(card: card, quality: quality)
        if let cardIndex = deck.cards.firstIndex(where: { $0.id == updated.id }) {
            deck.cards[cardIndex] = updated
        }
        store.upsert(deck, in: \.decks)

        ratings += 1
        switch quality {
        case 1, 2: againCount += 1
        case 3: hardCount += 1
        case 4: goodCount += 1
        default: easyCount += 1
        }

        if index + 1 >= queue.count {
            finished = true
            logSessionIfNeeded()
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                index += 1
                revealed = false
            }
        }
    }

    private func logSessionIfNeeded() {
        guard !didLogSession, ratings > 0 else { return }
        didLogSession = true
        let minutes = max(1, Int(Double(ratings) * 0.75))
        store.upsert(LearningSession(
            date: Date(),
            minutes: minutes,
            subjectID: deck?.subjectID,
            note: "\(ratings) Karten wiederholt · \(deck?.name ?? "Karteikarten")",
            source: "Karteikarten"
        ), in: \.learningSessions)
        store.log("\(ratings) Karteikarten wiederholt", symbol: "rectangle.on.rectangle.angled")
        app.showToast("Lerneinheit gespeichert")
    }
}
