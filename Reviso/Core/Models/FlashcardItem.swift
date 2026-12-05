import Foundation
import SwiftUI

struct FlashcardItem: Identifiable, Hashable, Codable {
    let id: UUID
    let chapterID: String
    let topicTitle: String
    var question: String
    var answer: String
    var keyPoints: [String]
    var tintIndex: Int
    var isBookmarked: Bool = false
    var sourceDocumentID: UUID? = nil
    var generationVersion: Int? = nil

    // FSRS / SM-2 Spaced-Repetition State
    var stabilityDays: Double = 0
    var easeFactor: Double = 2.5
    var repetitions: Int = 0
    var lapses: Int = 0
    var lastReviewedAt: Date? = nil
    var nextReviewAt: Date? = nil
    var lastRating: ReviewRating? = nil
    /// Added with CardScheduler. Optional so cards saved by older versions still decode.
    var difficulty: Double? = nil
    var learningStep: Int? = nil

    /// Existing ease factor maps to difficulty: 2.5 -> 3.5, 1.3 -> 7.1 (clamped 1...10).
    var resolvedDifficulty: Double {
        difficulty ?? min(10, max(1, 11 - 3 * easeFactor))
    }

    var memory: CardMemory {
        get {
            CardMemory(stability: stabilityDays, difficulty: resolvedDifficulty, repetitions: repetitions,
                       lapses: lapses, learningStep: learningStep, lastReviewedAt: lastReviewedAt, dueAt: nextReviewAt)
        }
        set {
            stabilityDays = newValue.stability
            difficulty = newValue.difficulty
            repetitions = newValue.repetitions
            lapses = newValue.lapses
            learningStep = newValue.learningStep
            lastReviewedAt = newValue.lastReviewedAt
            nextReviewAt = newValue.dueAt
            easeFactor = min(3.2, max(1.3, (11 - newValue.difficulty) / 3))
        }
    }
}

enum ReviewLogSource: String, Codable {
    case manual, spokenAuto
}

/// Append-only record of every flashcard review; needed to calibrate and validate the scheduler.
struct ReviewLog: Identifiable, Codable {
    let id: UUID
    let cardID: UUID
    let at: Date
    let rating: ReviewRating
    let source: ReviewLogSource
    let scheduledDays: Double?   // interval the scheduler had planned (nil for first review)
    let actualDays: Double?      // time actually elapsed since previous review
    let predictedRecall: Double? // scheduler's R(t) before this review
}
