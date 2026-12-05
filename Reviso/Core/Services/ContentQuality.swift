import Foundation

/// Source-grounding and question-quality checks shared by the on-device model path and the extractive path.
/// Pure functions so they can be tested without a model.
enum ContentQuality {
    /// Share of the answer's content words that occur in the source. 1.0 = every word is supported.
    static func sourceSupport(of answer: String, sourceTokens: Set<String>) -> Double {
        let tokens = MindMapDocumentUnderstanding.tokens(answer)
        guard !tokens.isEmpty else { return 0 }
        return Double(tokens.intersection(sourceTokens).count) / Double(tokens.count)
    }

    /// An answer is acceptable only when almost all of its content words appear in the source. Allows a little
    /// slack for OCR spelling repairs, but a blanket pass (the old "source contains '..' or '|'" rule) is gone.
    static func isSupported(_ answer: String, sourceTokens: Set<String>, minimum: Double = 0.8) -> Bool {
        sourceSupport(of: answer, sourceTokens: sourceTokens) >= minimum
    }

    /// True when the question already gives the answer away ("What is chlorophyll? Chlorophyll is ...").
    static func questionLeaksAnswer(question: String, answer: String) -> Bool {
        let answerTokens = MindMapDocumentUnderstanding.tokens(answer)
        guard !answerTokens.isEmpty else { return false }
        let shared = Double(answerTokens.intersection(MindMapDocumentUnderstanding.tokens(question)).count)
        return answerTokens.count == 1 ? shared == 1 : shared / Double(answerTokens.count) >= 0.7
    }

    /// Picks up to `limit` items spread across the whole list, always keeping the first and last, so a long
    /// chapter is covered end to end instead of only its opening pages.
    static func sampleEvenly<T>(_ items: [T], limit: Int) -> [T] {
        guard limit > 0 else { return [] }
        guard items.count > limit else { return items }
        guard limit > 1 else { return [items[0]] }
        return (0..<limit).map { items[Int((Double($0) * Double(items.count - 1) / Double(limit - 1)).rounded())] }
    }

    /// Shuffles options so the correct answer is not in a predictable slot.
    static func shuffledOptions<G: RandomNumberGenerator>(correct: String, distractors: [String], using generator: inout G) -> (options: [String], correctIndex: Int) {
        let options = ([correct] + distractors).shuffled(using: &generator)
        return (options, options.firstIndex(of: correct) ?? 0)
    }

    static func shuffledOptions(correct: String, distractors: [String]) -> (options: [String], correctIndex: Int) {
        var generator = SystemRandomNumberGenerator()
        return shuffledOptions(correct: correct, distractors: distractors, using: &generator)
    }

    /// Model questions first, then extractive ones that are not duplicates, so a weak model run never shrinks the quiz.
    static func mergeQuiz(primary: [QuizQuestionItem], fallback: [QuizQuestionItem], count: Int) -> [QuizQuestionItem] {
        var result: [QuizQuestionItem] = []
        var seen = Set<String>()
        for item in primary + fallback where result.count < count {
            if seen.insert(MindMapDocumentUnderstanding.key(item.question)).inserted { result.append(item) }
        }
        return result
    }
}
