import Foundation

/// Spaced Repetition nach SM-2. Qualität: 0–2 nicht gewusst, 3 schwer,
/// 4 gut, 5 leicht.
enum FlashcardEngine {
    @discardableResult
    static func review(card: Flashcard, quality: Int, now: Date = Date()) -> Flashcard {
        var card = card
        let q = min(5, max(0, quality))
        let previousEase = max(1.3, card.easeFactor)
        let updatedEase = max(1.3, previousEase + (0.1 - Double(5 - q) * (0.08 + Double(5 - q) * 0.02)))

        if q < 3 {
            card.repetitions = 0
            card.intervalDays = 1
            card.lapses += 1
            card.easeFactor = updatedEase
        } else {
            card.repetitions += 1
            card.easeFactor = updatedEase
            switch card.repetitions {
            case 1: card.intervalDays = 1
            case 2: card.intervalDays = 6
            default: card.intervalDays = max(1, Int((Double(max(1, card.intervalDays)) * updatedEase).rounded()))
            }
        }
        card.lastReviewed = now
        card.dueDate = DateKit.adding(days: card.intervalDays, to: DateKit.startOfDay(now))
        return card
    }

    static func dueCards(_ cards: [Flashcard], on date: Date = Date()) -> [Flashcard] {
        cards.filter { $0.dueDate <= date || $0.isNew }
    }

    static func dueCount(_ cards: [Flashcard], on date: Date = Date()) -> Int {
        dueCards(cards, on: date).count
    }

    static func averageEase(_ cards: [Flashcard]) -> Double {
        guard !cards.isEmpty else { return 2.5 }
        return cards.reduce(0) { $0 + $1.easeFactor } / Double(cards.count)
    }

    static func nextReview(in cards: [Flashcard]) -> Date? {
        cards.map(\.dueDate).min()
    }

    static func intervalLabel(_ days: Int) -> String {
        switch days {
        case 0: return "jetzt"
        case 1: return "morgen"
        case 2...6: return "in \(days) Tagen"
        case 7...13: return "in 1 Woche"
        case 14...29: return "in \(days / 7) Wochen"
        case 30...59: return "in 1 Monat"
        case 60...364: return "in \(days / 30) Monaten"
        default: return "in über 1 Jahr"
        }
    }
}
