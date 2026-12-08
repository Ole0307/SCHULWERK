import SwiftUI
import AppKit

/// Aktive Lernsitzung für genau das Deck aus dem `FlashcardStudyRequest`.
/// Die Sitzung wird beim Erscheinen vorbereitet, mischt die Karten und zeigt
/// sofort die erste Karte. Ein neuer Request erhält über die ID einen frischen
/// Zustand, damit keine alte Sitzung mit einem anderen Deck weiterläuft.
struct FlashcardStudyView: View {
    let request: FlashcardStudyRequest

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var activeMode: FlashcardStudyMode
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

    init(request: FlashcardStudyRequest) {
        self.request = request
        _activeMode = State(initialValue: request.mode)
    }

    private var deck: FlashcardDeck? {
        store.data.decks.first { $0.id == request.deckID }
    }

    private var deckIsEmpty: Bool {
        deck?.cards.isEmpty ?? true
    }

    private var currentCard: Flashcard? {
        guard let deck, queue.indices.contains(index) else { return nil }
        return deck.cards.first { $0.id == queue[index] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            header
            Divider().opacity(0.5)

            if deck == nil {
                missingDeckState
            } else if !started {
                ProgressView("Lernsitzung wird vorbereitet …")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if finished && ratings == 0 {
                if deckIsEmpty {
                    emptyDeckState
                } else {
                    noDueCardsState
                }
            } else if finished {
                summary
            } else if let card = currentCard {
                cardView(card)
            } else {
                SWEmptyState(
                    symbol: "checkmark.seal",
                    title: "Nichts zu wiederholen",
                    message: "Dieses Deck hat aktuell keine Karten für diese Sitzung."
                )
                Spacer()
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 660, height: 600)
        .background(Color.swCanvas)
        .onAppear { startIfNeeded() }
        .onChange(of: deck?.id) { _, _ in startIfNeeded() }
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
                Text(activeMode.title)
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

    private var missingDeckState: some View {
        SWEmptyState(
            symbol: "questionmark.folder",
            title: "Deck nicht gefunden",
            message: "Das Deck wurde gelöscht oder ist nicht mehr verfügbar.",
            actionTitle: "Schließen"
        ) {
            dismiss()
        }
        .frame(maxHeight: .infinity)
    }

    private var emptyDeckState: some View {
        SWEmptyState(
            symbol: "rectangle.on.rectangle",
            title: "Noch keine Karten",
            message: "Dieses Deck enthält noch keine Karten. Lege im Deck zuerst eine Karte an.",
            actionTitle: "Schließen"
        ) {
            dismiss()
        }
        .frame(maxHeight: .infinity)
    }

    private var noDueCardsState: some View {
        SWEmptyState(
            symbol: "checkmark.seal",
            title: "Keine Karten fällig",
            message: "Alle Karten dieses Decks sind für später geplant. Du kannst jetzt alle Karten lernen.",
            actionTitle: "Alle Karten lernen"
        ) {
            startAllCards()
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func cardView(_ card: Flashcard) -> some View {
        if !queue.isEmpty {
            SWProgressBar(
                value: Double(index) / Double(max(1, queue.count)),
                tint: store.subjectColor(deck?.subjectID),
                height: 4
            )
        }

        ScrollView {
            VStack(spacing: SWSpacing.md) {
                Text(card.front)
                    .font(.system(size: 22, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, SWSpacing.lg)

                if let imageName = card.imageName,
                   let image = NSImage(contentsOf: store.attachmentsDirectory.appendingPathComponent(imageName)) {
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
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous)
                .strokeBorder(Color.swStroke)
        )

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
        let plan = FlashcardStudyPlan(deck: deck, mode: activeMode)
        queue = plan.cardIDs
        finished = queue.isEmpty
    }

    private func startAllCards() {
        guard let deck else { return }
        activeMode = .all
        started = true
        queue = FlashcardStudyPlan(deck: deck, mode: .all).cardIDs
        index = 0
        revealed = false
        finished = queue.isEmpty
        ratings = 0
        againCount = 0
        hardCount = 0
        goodCount = 0
        easyCount = 0
        didLogSession = false
    }

    private func rate(_ quality: Int) {
        guard let card = currentCard,
              var deck = store.data.decks.first(where: { $0.id == request.deckID }) else { return }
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
