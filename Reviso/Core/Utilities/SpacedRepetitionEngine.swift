import Foundation
import SwiftUI

// MARK: - Spaced-Repetition & Evaluation Algorithm Engine

enum SpacedRepetitionEngine {
    static func previewInterval(for card: FlashcardItem, rating: ReviewRating) -> (days: Double, label: String) {
        let p = CardScheduler.preview(card.memory, grade: rating.grade)
        return (p.days, p.label)
    }

    static func applyReview(to card: inout FlashcardItem, rating: ReviewRating, at now: Date = Date()) {
        card.memory = CardScheduler.next(card.memory, grade: rating.grade, at: now, fuzz: Double.random(in: -1...1))
        card.lastRating = rating
    }

    /// A key idea counts as covered when enough of its distinctive words appear in the answer: at least 40% of them
    /// (never fewer than two when the idea has three or more). One shared word is not an explanation, and a
    /// scribble is only credited through whatever text was read from it, so `hasPencilNotes` gives no free credit.
    static func evaluateExplainItBack(
        prompt: ExplainPromptItem,
        spokenTranscript: String,
        hasPencilNotes: Bool
    ) -> [Bool] {
        let normalized = spokenTranscript.lowercased()
        let spoken = MindMapDocumentUnderstanding.tokens(spokenTranscript)
        return prompt.keyIdeas.map { idea in
            let keywords = Set(idea.keywords.map { $0.lowercased() }.filter { $0.count > 2 })
            guard !keywords.isEmpty else { return false }
            let hits = keywords.filter { spoken.contains($0) || normalized.contains($0) }.count
            let needed = keywords.count <= 2 ? 1 : max(2, Int(ceil(Double(keywords.count) * 0.4)))
            return hits >= needed
        }
    }

    static func scheduleTopic(_ item: inout TopicScheduleItem, recallScore: Int, at now: Date = Date()) {
        let intervalDays: Int
        if recallScore < 55 {
            item.repetitions = 0
            item.stabilityDays = 1
            intervalDays = 1
        } else if recallScore < 75 {
            intervalDays = item.repetitions == 0 ? 2 : max(2, Int(round(item.stabilityDays * 1.4)))
            item.repetitions += 1
            item.stabilityDays = Double(intervalDays)
        } else if recallScore < 90 {
            intervalDays = item.repetitions == 0 ? 3 : max(3, Int(round(item.stabilityDays * 2.0)))
            item.repetitions += 1
            item.stabilityDays = Double(intervalDays)
        } else {
            intervalDays = item.repetitions == 0 ? 5 : max(4, Int(round(item.stabilityDays * 2.5)))
            item.repetitions += 1
            item.stabilityDays = Double(intervalDays)
        }
        item.lastRecallScore = recallScore
        item.lastStudiedAt = now
        let startOfTarget = Calendar.current.startOfDay(for: now)
        item.nextReviewAt = Calendar.current.date(byAdding: .day, value: intervalDays, to: startOfTarget) ?? now
    }
}
