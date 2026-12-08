import Foundation

enum FlashcardStudyMode: String, CaseIterable, Identifiable, Hashable {
    case due
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .due: return "Fällige Karten"
        case .all: return "Alle Karten"
        }
    }

    /// Für den direkten „Lernen“-Einstieg: fällige Karten, sonst alle Karten.
    /// So öffnet der Button bei einem Deck ohne fällige Karten keine leere
    /// Sitzung, sondern eine sinnvolle Alternative.
    static func preferred(for deck: FlashcardDeck, now: Date = Date()) -> FlashcardStudyMode {
        FlashcardEngine.dueCards(deck.cards, on: now).isEmpty ? .all : .due
    }
}

/// Deck- und modusgebundene Anfrage für eine Lernsitzung. Jede Anfrage hat
/// eine eigene ID, damit eine neue Sitzung nicht den Zustand einer bereits
/// geöffneten Sitzung mit einem anderen Deck weiterverwendet.
struct FlashcardStudyRequest: Identifiable, Equatable {
    let id = UUID()
    let deckID: UUID
    let mode: FlashcardStudyMode

    static func start(
        deck: FlashcardDeck,
        mode: FlashcardStudyMode? = nil,
        now: Date = Date()
    ) -> FlashcardStudyRequest {
        FlashcardStudyRequest(
            deckID: deck.id,
            mode: mode ?? .preferred(for: deck, now: now)
        )
    }
}

/// Testbare Vorbereitung einer Lernsitzung: wählt ausschließlich Karten des
/// übergebenen Decks, filtert je nach Modus und mischt die Reihenfolge.
struct FlashcardStudyPlan: Equatable {
    let deckID: UUID
    let mode: FlashcardStudyMode
    let cardIDs: [UUID]
    let deckCardCount: Int

    init(
        deck: FlashcardDeck,
        mode: FlashcardStudyMode,
        now: Date = Date(),
        shuffle: ([UUID]) -> [UUID] = { $0.shuffled() }
    ) {
        self.deckID = deck.id
        self.mode = mode
        self.deckCardCount = deck.cards.count

        let pool: [Flashcard]
        switch mode {
        case .due:
            pool = FlashcardEngine.dueCards(deck.cards, on: now)
        case .all:
            pool = deck.cards
        }
        cardIDs = shuffle(pool.map(\.id))
    }

    var isEmpty: Bool { cardIDs.isEmpty }
    var isDeckEmpty: Bool { deckCardCount == 0 }
}
