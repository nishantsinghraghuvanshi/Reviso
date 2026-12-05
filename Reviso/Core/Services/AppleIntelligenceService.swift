import Foundation
import NaturalLanguage

#if canImport(FoundationModels)
import FoundationModels
#endif

struct GeneratedStudyPackResult: Sendable {
    let detectedTopics: [String]
    let sections: [StudyNoteSection]
    let flashcards: [FlashcardItem]
    let quizQuestions: [QuizQuestionItem]
    let mindMap: MindMapDocument
    let engineLabel: String
    let usedAppleIntelligence: Bool
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
private struct AIGeneratedFlashcardItem {
    @Guide(description: "Short topic heading from the notes")
    var topic: String
    @Guide(description: "Clear, grammatically correct study question ending with a question mark")
    var question: String
    @Guide(description: "Accurate, complete answer based only on the notes, fixing any OCR spelling typos")
    var answer: String
    @Guide(description: "One concise key exam fact from the notes")
    var keyPoint: String
}

@available(iOS 26.0, *)
@Generable
private struct AIGeneratedFlashcardBatch {
    @Guide(description: "Up to 8 distinct high-quality flashcards strictly grounded in the notes")
    var cards: [AIGeneratedFlashcardItem]
}

@available(iOS 26.0, *)
@Generable
private struct AIGeneratedQuizItem {
    @Guide(description: "Short topic heading from the notes")
    var topic: String
    @Guide(description: "Clear multiple-choice question ending with a question mark")
    var question: String
    @Guide(description: "The single correct answer strictly from the notes")
    var correctAnswer: String
    @Guide(description: "Plausible wrong option 1")
    var distractor1: String
    @Guide(description: "Plausible wrong option 2")
    var distractor2: String
    @Guide(description: "Plausible wrong option 3")
    var distractor3: String
    @Guide(description: "Brief 1-sentence explanation grounded in the notes")
    var explanation: String
}

@available(iOS 26.0, *)
@Generable
private struct AIGeneratedQuizBatch {
    @Guide(description: "Up to 6 distinct multiple-choice questions strictly grounded in the notes")
    var questions: [AIGeneratedQuizItem]
}
#endif

// Study activities stay grounded in imported text; when Apple Intelligence is available on-device,
// FoundationModels refines and fixes OCR/phrasing errors while preserving source facts.
enum AppleIntelligenceService {
    static var isAppleIntelligenceAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    static var engineBadgeTitle: String {
        isAppleIntelligenceAvailable ? "Apple Intelligence" : "Chapter notes"
    }

    static var availabilityDescription: String {
        isAppleIntelligenceAvailable
            ? "On-device Apple Intelligence cleans OCR errors and builds flashcards and quizzes strictly from your imported notes."
            : "Study activities use only the readable material you import."
    }

    static func detectTopics(from text: String, chapter: ChapterItem) async -> [String] {
        guard UploadedStudyContent.isReadable(text) else { return [] }
        return UploadedStudyContent.topics(in: text, chapterTitle: chapter.title)
    }

    static func generateStudyPack(
        for chapter: ChapterItem,
        subjectName: String,
        sourceTitle: String,
        extractedText: String,
        selectedTopics: [String]
    ) async throws -> GeneratedStudyPackResult {
        let text = try UploadedStudyContent.requireText(extractedText)
        let detected = UploadedStudyContent.topics(in: text, chapterTitle: chapter.title)
        let topics = selectedTopics.isEmpty ? detected : UploadedStudyContent.topics(in: text, preferred: selectedTopics)
        // Only filter flashcards to a topic subset when the user intentionally narrowed down the detected topics.
        let flashcardTopicFilter = (!selectedTopics.isEmpty && topics.count < detected.count) ? topics : []
        let document = MindMapDocumentUnderstanding.read(text, title: sourceTitle, chapterTitle: chapter.title)
        let sections = document.sections.filter { !$0.paragraphs.isEmpty }.map {
            StudyNoteSection(
                id: $0.id,
                heading: $0.title == "Source notes" ? sourceTitle : $0.title,
                body: $0.paragraphs.joined(separator: "\n\n")
            )
        }
        let map = try IntelligentMindMapService.localMap(for: chapter, sourceTitle: sourceTitle, text: text)

        var flashcards = UploadedStudyContent.flashcards(
            chapter: chapter,
            text: text,
            count: 24,
            preferredTopics: flashcardTopicFilter
        )
        var quizQuestions = UploadedStudyContent.quiz(chapter: chapter, text: text, count: 12)
        var usedAI = false

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            if let aiCards = await refineFlashcardsWithFoundationModels(
                chapter: chapter,
                text: text,
                draftCards: flashcards,
                count: 24,
                focus: .balanced
            ), !aiCards.isEmpty {
                flashcards = aiCards
                usedAI = true
            }
            if let aiQuiz = await generateQuizWithFoundationModels(
                chapter: chapter,
                text: text,
                count: 10
            ), !aiQuiz.isEmpty {
                quizQuestions = ContentQuality.mergeQuiz(primary: aiQuiz, fallback: quizQuestions, count: 12)
                usedAI = true
            }
        }
        #endif

        return GeneratedStudyPackResult(
            detectedTopics: topics,
            sections: sections,
            flashcards: flashcards,
            quizQuestions: quizQuestions,
            mindMap: map,
            engineLabel: usedAI ? "Apple Intelligence" : engineBadgeTitle,
            usedAppleIntelligence: usedAI
        )
    }

    static func generateFlashcards(
        for chapter: ChapterItem,
        subjectName: String,
        count: Int,
        focus: FlashcardFocus,
        notesText: String?,
        preferredTopics: [String]
    ) async -> (cards: [FlashcardItem], engineLabel: String) {
        guard let text = try? UploadedStudyContent.requireText(notesText) else { return ([], engineBadgeTitle) }
        var cards = UploadedStudyContent.flashcards(
            chapter: chapter,
            text: text,
            count: count,
            preferredTopics: preferredTopics,
            focus: focus
        )
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            if let aiCards = await refineFlashcardsWithFoundationModels(
                chapter: chapter,
                text: text,
                draftCards: cards,
                count: count,
                focus: focus
            ), !aiCards.isEmpty {
                cards = aiCards
                return (cards, "Apple Intelligence")
            }
        }
        #endif
        return (cards, engineBadgeTitle)
    }

    static func generateMindMap(
        for chapter: ChapterItem,
        subjectName: String,
        sourceTitle: String,
        notesText: String?
    ) async throws -> (map: MindMapDocument, engineLabel: String) {
        let text = try UploadedStudyContent.requireText(notesText)
        return (try IntelligentMindMapService.localMap(for: chapter, sourceTitle: sourceTitle, text: text), engineBadgeTitle)
    }

    static func evaluateExplainItBack(
        prompt: ExplainPromptItem,
        chapter: ChapterItem,
        transcript: String,
        hasPencilNotes: Bool
    ) async -> (coverage: [Bool], feedback: String, usedAppleIntelligence: Bool) {
        guard prompt.sourceDocumentID != nil else { return ([], UploadedStudyContent.importMessage, false) }
        let flags = SpacedRepetitionEngine.evaluateExplainItBack(
            prompt: prompt,
            spokenTranscript: transcript,
            hasPencilNotes: hasPencilNotes
        )
        let missed = zip(prompt.keyIdeas, flags).filter { !$0.1 }.map(\.0.title)
        let feedback = missed.isEmpty
            ? "Good explanation. You covered the key idea."
            : "You missed: \(missed.joined(separator: ", ")). Compare with the model answer below, then try again or move on."
        return (flags, feedback, false)
    }

    static func answerStudyQuestion(
        question: String,
        chapterTitle: String,
        notesContext: String
    ) async -> (answer: String, engineLabel: String) {
        guard let text = try? UploadedStudyContent.requireText(notesContext) else {
            return (UploadedStudyContent.importMessage, engineBadgeTitle)
        }
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return ("Ask a question about this chapter.", engineBadgeTitle) }
        let points = StudyQuestionBuilder.points(in: text, chapterTitle: chapterTitle)
        let pointFacts = points.map { "\($0.subject): \($0.shortAnswer)" }
        let rawFacts = UploadedStudyContent.facts(in: text)
        let facts = pointFacts.isEmpty ? rawFacts : pointFacts
        let lower = question.lowercased()
        if lower.contains("summary") || lower.contains("summari") {
            let summaryItems = facts.isEmpty ? rawFacts : facts
            guard !summaryItems.isEmpty else { return (UploadedStudyError.insufficientContent.localizedDescription, engineBadgeTitle) }
            return (summaryItems.prefix(4).map { "• " + $0 }.joined(separator: "\n"), engineBadgeTitle)
        }
        let stop: Set<String> = ["explain", "what", "where", "when", "which", "does", "about", "please", "simply", "clearly", "student", "class", "cbse", "exam", "points", "give", "this", "that", "with", "from", "your", "material", "notes", "concept", "topic", "question"]
        let terms = MindMapDocumentUnderstanding.tokens(question).subtracting(stop)
        let searchPool = pointFacts + rawFacts
        let candidates: [(index: Int, fact: String, score: Int)] = searchPool.enumerated().map { index, fact in
            let score = terms.intersection(MindMapDocumentUnderstanding.tokens(fact)).count
            return (index: index, fact: fact, score: score)
        }
        var seenFacts = Set<String>()
        let scored = candidates.filter { $0.score > 0 }.sorted { first, second in
            if first.score == second.score { return first.index < second.index }
            return first.score > second.score
        }.filter { seenFacts.insert(MindMapDocumentUnderstanding.key($0.fact)).inserted }
        guard !scored.isEmpty else {
            return ("These notes do not cover that question. Add notes that explain this topic.", engineBadgeTitle)
        }
        return (scored.prefix(3).map { "• " + $0.fact }.joined(separator: "\n"), engineBadgeTitle)
    }

    // MARK: - On-Device FoundationModels Refinement

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func refineFlashcardsWithFoundationModels(
        chapter: ChapterItem,
        text: String,
        draftCards: [FlashcardItem],
        count: Int,
        focus: FlashcardFocus
    ) async -> [FlashcardItem]? {
        // Spread the model calls over the whole document, not just its first ~9,000 characters.
        let chunks = ContentQuality.sampleEvenly(DocumentTopicExtractor.chunks(from: text, maximumCharacters: 3000), limit: 6)
        guard !chunks.isEmpty else { return nil }
        let perChunkQuota = max(3, Int((Double(count) / Double(chunks.count)).rounded(.up)))

        let instructions = """
        You are an academic study assistant creating flashcards strictly from the student's uploaded notes.
        Rules:
        1. Write clear, natural, grammatically correct questions ending with '?'.
        2. Use ONLY facts present in the provided notes. Never invent external facts.
        3. For answers and keyPoint, quote the relevant phrase or sentence from the notes directly whenever it is readable, fixing only clear OCR spelling errors or broken fragments.
        Focus mode: \(focus.rawValue).
        """

        var generated: [FlashcardItem] = []
        var seenQuestions = Set<String>()
        var seenAnswers = Set<String>()
        let sourceTokens = MindMapDocumentUnderstanding.tokens(text)
        let sourceSentences = UploadedStudyContent.facts(in: text)

        for chunk in chunks where generated.count < count {
            let chunkStart = generated.count
            // Only drafts that come from this excerpt are useful context for it.
            let draftSummary = draftCards.filter { DocumentTopicExtractor.isGrounded($0.answer, in: chunk) }.prefix(6)
                .map { "Q: \($0.question) | A: \($0.answer)" }.joined(separator: "\n")
            let session = LanguageModelSession(instructions: instructions)
            let prompt = """
            Chapter: \(chapter.title)
            Uploaded Notes:
            \(chunk)

            Draft extractive items to fix or expand (if helpful):
            \(draftSummary)

            Generate clear, error-free flashcards covering all distinct concepts in this excerpt.
            """
            guard let response = try? await session.respond(to: prompt, generating: AIGeneratedFlashcardBatch.self) else {
                continue
            }
            for item in response.content.cards where generated.count < count && generated.count - chunkStart < perChunkQuota {
                let q = item.question.trimmingCharacters(in: .whitespacesAndNewlines)
                let rawAnswer = item.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                let rawKeyPoint = item.keyPoint.trimmingCharacters(in: .whitespacesAndNewlines)
                let topic = item.topic.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty, !rawAnswer.isEmpty, q.hasSuffix("?") else { continue }

                let answerTokens = MindMapDocumentUnderstanding.tokens(rawAnswer)
                guard !answerTokens.isEmpty, !answerTokens.intersection(sourceTokens).isEmpty else { continue }

                // Prefer exact source grounding when available; keep AI-rephrased fixes when the source has OCR/spelling defects.
                let groundedAnswer: String
                if DocumentTopicExtractor.isGrounded(rawAnswer, in: text) || DocumentTopicExtractor.isGrounded(rawAnswer, in: StudyTextNormalizer.clean(text)) {
                    groundedAnswer = rawAnswer
                } else if let matchedSentence = bestGroundedSentence(for: rawAnswer, in: sourceSentences),
                          !hasObviousOCRNoise(matchedSentence) {
                    groundedAnswer = matchedSentence
                } else if hasObviousOCRNoise(text), ContentQuality.isSupported(rawAnswer, sourceTokens: sourceTokens) {
                    // Noisy source: accept a repaired answer only if nearly all of its words come from the source.
                    groundedAnswer = rawAnswer
                } else {
                    continue
                }
                guard !ContentQuality.questionLeaksAnswer(question: q, answer: groundedAnswer) else { continue }

                let groundedKeyPoint: String
                if DocumentTopicExtractor.isGrounded(rawKeyPoint, in: text) {
                    groundedKeyPoint = rawKeyPoint
                } else {
                    groundedKeyPoint = groundedAnswer
                }

                let key = MindMapDocumentUnderstanding.key(q)
                let answerKey = MindMapDocumentUnderstanding.key(groundedAnswer)
                guard !seenQuestions.contains(key), !seenAnswers.contains(answerKey) else { continue }
                seenQuestions.insert(key); seenAnswers.insert(answerKey)
                generated.append(FlashcardItem(
                    id: UUID(),
                    chapterID: chapter.id,
                    topicTitle: topic.isEmpty ? chapter.title : topic,
                    question: q,
                    answer: groundedAnswer,
                    keyPoints: [groundedKeyPoint],
                    tintIndex: generated.count % 4,
                    generationVersion: DocumentTopicExtractor.isGrounded(groundedAnswer, in: text) ? 2 : 3,
                    nextReviewAt: Date()
                ))
            }
        }

        // Preserve any additional high-quality extractive draft cards not covered by the AI batch.
        for draft in draftCards where generated.count < count {
            let key = MindMapDocumentUnderstanding.key(draft.question)
            let answerKey = MindMapDocumentUnderstanding.key(draft.answer)
            if !seenQuestions.contains(key), !seenAnswers.contains(answerKey) {
                seenQuestions.insert(key); seenAnswers.insert(answerKey)
                generated.append(draft)
            }
        }
        return generated.isEmpty ? nil : generated
    }

    @available(iOS 26.0, *)
    private static func generateQuizWithFoundationModels(
        chapter: ChapterItem,
        text: String,
        count: Int
    ) async -> [QuizQuestionItem]? {
        let chunks = ContentQuality.sampleEvenly(DocumentTopicExtractor.chunks(from: text, maximumCharacters: 3000), limit: 4)
        guard !chunks.isEmpty else { return nil }
        let perChunkQuota = max(2, Int((Double(count) / Double(chunks.count)).rounded(.up)))

        let instructions = """
        You are an academic exam-question writer creating multiple-choice questions strictly from the student's notes.
        Every correctAnswer, distractor, and explanation MUST be a short phrase or fact quoted directly from the notes. Never invent options absent from the notes.
        """
        var questions: [QuizQuestionItem] = []
        var seen = Set<String>()
        let sourceTokens = MindMapDocumentUnderstanding.tokens(text)
        let sourceSentences = UploadedStudyContent.facts(in: text)
        let fallbackPoints = StudyQuestionBuilder.points(in: text, chapterTitle: chapter.title)

        for chunk in chunks where questions.count < count {
            let chunkStart = questions.count
            let session = LanguageModelSession(instructions: instructions)
            let prompt = """
            Chapter: \(chapter.title)
            Notes:
            \(chunk)

            Create up to 6 clear multiple-choice questions strictly from these notes. Use only phrases present in the notes for options and explanations.
            """
            guard let response = try? await session.respond(to: prompt, generating: AIGeneratedQuizBatch.self) else {
                continue
            }
            for item in response.content.questions where questions.count < count && questions.count - chunkStart < perChunkQuota {
                let q = item.question.trimmingCharacters(in: .whitespacesAndNewlines)
                let rawCorrect = item.correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty, !rawCorrect.isEmpty, q.hasSuffix("?") else { continue }
                let overlap = MindMapDocumentUnderstanding.tokens(rawCorrect).intersection(sourceTokens)
                guard !overlap.isEmpty else { continue }

                let correct = DocumentTopicExtractor.isGrounded(rawCorrect, in: text)
                    ? rawCorrect
                    : (bestGroundedSentence(for: rawCorrect, in: sourceSentences) ?? rawCorrect)
                guard DocumentTopicExtractor.isGrounded(correct, in: text) else { continue }

                let rawExplanation = item.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
                let explanation: String
                if !rawExplanation.isEmpty, DocumentTopicExtractor.isGrounded(rawExplanation, in: text) {
                    explanation = rawExplanation
                } else if let matched = bestGroundedSentence(for: rawExplanation.isEmpty ? correct : rawExplanation, in: sourceSentences) {
                    explanation = matched
                } else {
                    explanation = correct
                }

                let rawDistractors = [item.distractor1, item.distractor2, item.distractor3]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty && DocumentTopicExtractor.isGrounded($0, in: text) }
                let poolDistractors = fallbackPoints.map(\.shortAnswer).filter {
                    DocumentTopicExtractor.isGrounded($0, in: text)
                        && !StudyTextNormalizer.supports($0, in: correct)
                        && !StudyTextNormalizer.supports(correct, in: $0)
                }

                var uniqueOpts: [String] = [correct]
                var optKeys = Set([MindMapDocumentUnderstanding.key(correct)])
                for opt in (rawDistractors + poolDistractors) where uniqueOpts.count < 4 {
                    let k = MindMapDocumentUnderstanding.key(opt)
                    if !k.isEmpty, optKeys.insert(k).inserted {
                        uniqueOpts.append(opt)
                    }
                }
                guard uniqueOpts.count >= 3, !ContentQuality.questionLeaksAnswer(question: q, answer: correct),
                      seen.insert(MindMapDocumentUnderstanding.key(q)).inserted else { continue }
                let placed = ContentQuality.shuffledOptions(correct: correct, distractors: Array(uniqueOpts.dropFirst()))
                uniqueOpts = placed.options
                let correctIdx = placed.correctIndex
                questions.append(QuizQuestionItem(
                    id: UUID(),
                    chapterID: chapter.id,
                    topicTitle: item.topic.isEmpty ? chapter.title : item.topic,
                    question: q,
                    options: uniqueOpts,
                    correctIndex: correctIdx,
                    explanation: explanation,
                    generationVersion: 3
                ))
            }
        }
        return questions.isEmpty ? nil : questions
    }

    private static func bestGroundedSentence(for candidate: String, in sentences: [String]) -> String? {
        let targetTokens = MindMapDocumentUnderstanding.tokens(candidate)
        guard !targetTokens.isEmpty else { return nil }
        var best: (sentence: String, score: Double)?
        for sentence in sentences {
            let sTokens = MindMapDocumentUnderstanding.tokens(sentence)
            guard !sTokens.isEmpty else { continue }
            let overlap = Double(targetTokens.intersection(sTokens).count)
            let score = overlap / Double(max(1, min(targetTokens.count, sTokens.count)))
            if score >= 0.55, score > (best?.score ?? 0) {
                best = (sentence, score)
            }
        }
        return best?.sentence
    }

    private static func hasObviousOCRNoise(_ text: String) -> Bool {
        text.contains("..") || text.contains("|") || text.contains("~")
    }
    #endif
}
