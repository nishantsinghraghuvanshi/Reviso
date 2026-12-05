import Foundation

/// Chooses and orders the cards for one flashcard session so it follows the schedule instead of replaying a saved list.
enum DeckBuilder {
    /// Order: learning/relearning steps that are due, overdue reviews (weakest memory first), new cards (capped),
    /// then, only if the student wants extra practice, cards that are not due yet (soonest first).
    static func session(from cards: [FlashcardItem], limit: Int, maxNew: Int = 12, includeUpcoming: Bool = true,
                        now: Date = Date(), calendar: Calendar = .current) -> [FlashcardItem] {
        guard limit > 0 else { return [] }
        let endOfToday = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: calendar.startOfDay(for: now)) ?? now

        // One card per question and per answer, keeping the one with the most history.
        var seenQuestions = Set<String>(), seenAnswers = Set<String>()
        let distinct = cards.sorted { ($0.lastReviewedAt ?? .distantPast) > ($1.lastReviewedAt ?? .distantPast) }.filter {
            let q = MindMapDocumentUnderstanding.key($0.question), a = MindMapDocumentUnderstanding.key($0.answer)
            guard !seenQuestions.contains(q), !seenAnswers.contains(a) else { return false }
            seenQuestions.insert(q); seenAnswers.insert(a)
            return true
        }
        // Restore original order so new cards follow the order of the source.
        let order = Dictionary(uniqueKeysWithValues: cards.enumerated().map { ($0.element.id, $0.offset) })
        let ordered = distinct.sorted { order[$0.id, default: 0] < order[$1.id, default: 0] }

        func isDue(_ card: FlashcardItem) -> Bool { (card.nextReviewAt ?? now) <= endOfToday }
        let learning = ordered.filter { isDue($0) && $0.learningStep != nil }
            .sorted { ($0.nextReviewAt ?? now) < ($1.nextReviewAt ?? now) }
        let reviews = ordered.filter { isDue($0) && $0.learningStep == nil && $0.lastReviewedAt != nil }
            .sorted { CardScheduler.retrievability($0.memory, at: now) < CardScheduler.retrievability($1.memory, at: now) }
        let fresh = ordered.filter { $0.lastReviewedAt == nil && $0.learningStep == nil }
        let upcoming = ordered.filter { !isDue($0) && $0.lastReviewedAt != nil }
            .sorted { ($0.nextReviewAt ?? now) < ($1.nextReviewAt ?? now) }

        var deck = learning + reviews + fresh.prefix(maxNew)
        if includeUpcoming, deck.count < limit { deck += upcoming }
        // A session is never empty just because everything is scheduled for later.
        if deck.isEmpty { deck = Array(fresh) + upcoming }
        return Array(deck.prefix(limit))
    }
}
