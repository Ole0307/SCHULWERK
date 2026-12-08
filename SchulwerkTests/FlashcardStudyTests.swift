import XCTest
@testable import SCHULWERK

final class FlashcardStudyTests: XCTestCase {
    private var now: Date {
        DateKit.calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))!
    }

    private func card(_ front: String, due: Date, isNew: Bool = false) -> Flashcard {
        var card = Flashcard(front: front, back: "Antwort \(front)")
        card.repetitions = isNew ? 0 : 2
        card.intervalDays = isNew ? 0 : 5
        card.dueDate = due
        return card
    }

    private func makeDeck() -> (deck: FlashcardDeck, due: Flashcard, new: Flashcard, future: Flashcard) {
        let due = card("Fällig", due: now.addingTimeInterval(-3600))
        let new = card("Neu", due: now.addingTimeInterval(86_400), isNew: true)
        let future = card("Später", due: now.addingTimeInterval(86_400))
        let deck = FlashcardDeck(
            name: "Netzwerktechnik",
            cards: [due, new, future]
        )
        return (deck, due, new, future)
    }

    func testDuePlanUsesOnlySelectedDeckAndDueOrNewCards() {
        let (deck, due, new, _) = makeDeck()
        let otherDeck = FlashcardDeck(
            name: "Anderes Deck",
            cards: [card("Fremd", due: now.addingTimeInterval(-60))]
        )

        let plan = FlashcardStudyPlan(
            deck: deck,
            mode: .due,
            now: now,
            shuffle: { $0 }
        )

        XCTAssertEqual(plan.deckID, deck.id)
        XCTAssertEqual(plan.mode, .due)
        XCTAssertEqual(Set(plan.cardIDs), Set([due.id, new.id]))
        XCTAssertFalse(plan.cardIDs.contains(otherDeck.cards[0].id))
        XCTAssertEqual(plan.cardIDs.count, 2)
        XCTAssertEqual(plan.cardIDs.first, due.id)
    }

    func testAllPlanIncludesFutureCardsAndUsesShuffleOrder() {
        let (deck, due, new, future) = makeDeck()
        let plan = FlashcardStudyPlan(
            deck: deck,
            mode: .all,
            now: now,
            shuffle: { Array($0.reversed()) }
        )

        XCTAssertEqual(plan.cardIDs, [future.id, new.id, due.id])
        XCTAssertEqual(plan.cardIDs.first, future.id)
        XCTAssertFalse(plan.isEmpty)
    }

    func testEmptyDeckAndNoDueDeckAreDistinguished() {
        let empty = FlashcardStudyPlan(
            deck: FlashcardDeck(name: "Leer"),
            mode: .due,
            now: now,
            shuffle: { $0 }
        )
        XCTAssertTrue(empty.isEmpty)
        XCTAssertTrue(empty.isDeckEmpty)

        let future = FlashcardDeck(
            name: "Später",
            cards: [card("Zukunft", due: now.addingTimeInterval(86_400))]
        )
        let noDue = FlashcardStudyPlan(
            deck: future,
            mode: .due,
            now: now,
            shuffle: { $0 }
        )
        XCTAssertTrue(noDue.isEmpty)
        XCTAssertFalse(noDue.isDeckEmpty)
    }

    func testDirectStudyPrefersDueCardsButFallsBackToAllCards() {
        let (deck, _, _, _) = makeDeck()
        XCTAssertEqual(FlashcardStudyMode.preferred(for: deck, now: now), .due)

        let future = FlashcardDeck(
            name: "Später",
            cards: [card("Zukunft", due: now.addingTimeInterval(86_400))]
        )
        XCTAssertEqual(FlashcardStudyMode.preferred(for: future, now: now), .all)
        XCTAssertEqual(FlashcardStudyMode.preferred(for: FlashcardDeck(name: "Leer"), now: now), .all)
    }

    func testStudyRequestKeepsSelectedDeckAndCreatesFreshSessionIdentity() {
        let (deck, _, _, _) = makeDeck()
        let first = FlashcardStudyRequest.start(deck: deck, now: now)
        let second = FlashcardStudyRequest.start(deck: deck, now: now)
        let all = FlashcardStudyRequest.start(deck: deck, mode: .all, now: now)

        XCTAssertEqual(first.deckID, deck.id)
        XCTAssertEqual(first.mode, .due)
        XCTAssertEqual(all.mode, .all)
        XCTAssertNotEqual(first.id, second.id)
    }
}
