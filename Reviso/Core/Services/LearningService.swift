import Foundation

// MARK: - Learning Service (Content Retrieval, Topic Quizzes, Short Revision & Analytics)

struct ShortRevisionRecommendation {
    let subject: SubjectItem
    let chapter: ChapterItem
    let reason: String
    let dueCount: Int
    let suggestedQuestionCount: Int
}

enum FlashcardMatchVerdict: Equatable {
    case correct(isStrong: Bool)
    case lags(missingPoint: String)
    case incorrect

    var badgeTitle: String {
        switch self {
        case .correct(let isStrong): return isStrong ? "Easy · Spot On" : "Medium · Correct"
        case .lags: return "Hard · Partially Right"
        case .incorrect: return "Again · Needs Review"
        }
    }

    var suggestedRating: ReviewRating {
        switch self {
        case .correct(let isStrong): return isStrong ? .easy : .good
        case .lags: return .hard
        case .incorrect: return .again
        }
    }
}

struct FlashcardAnswerEvaluation: Equatable {
    let verdict: FlashcardMatchVerdict
    let spokenFeedback: String
    let matchPercentage: Int
}

enum LearningService {
    /// Chapters the student has actually imported notes for, newest import first. Voice requests are answered from these.
    @MainActor
    static func chaptersWithMaterial(in store: AppStore) -> [(subject: SubjectItem, chapter: ChapterItem)] {
        var seen = Set<String>()
        return store.savedNotes
            .filter { store.isReadable($0) }
            .sorted { $0.importedAt > $1.importedAt }
            .compactMap { note -> (SubjectItem, ChapterItem)? in
                guard seen.insert(note.chapterID).inserted, let location = store.chapterLocation(forChapterID: note.chapterID) else { return nil }
                return (location.subject, location.chapter)
            }
    }

    private static let deicticTargets: Set<String> = ["this", "that", "it", "current", "this chapter", "that chapter", "this topic", "that topic",
                                                      "the chapter", "the topic", "these notes", "my notes", "my chapter", "uploaded material", "this one", "that one"]

    /// Finds the chapter a spoken request is about. It prefers chapters with imported notes, and looks inside the notes
    /// (not just titles) so "quiz me on respiration" finds the chapter that teaches respiration. With no topic it uses the chapter
    /// in focus, then the most recently imported one. It never falls back to a chapter that has no material.
    @MainActor
    static func resolveSubjectAndChapter(matching query: String?, in store: AppStore) -> (subject: SubjectItem, chapter: ChapterItem, topicTitle: String?)? {
        let material = chaptersWithMaterial(in: store)
        let raw = query?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let hasTopic = !raw.isEmpty && !deicticTargets.contains(raw)

        func focus() -> (SubjectItem, ChapterItem, String?)? {
            if let current = store.voiceTargetChapter, let entry = material.first(where: { $0.chapter.id == current.id }) {
                return (entry.subject, entry.chapter, store.voiceSelectedTopicTitle ?? entry.chapter.topics.first?.title)
            }
            return material.first.map { ($0.subject, $0.chapter, nil) }
        }
        guard hasTopic else { return focus() }

        // 1. Titles and detected topics of chapters that have notes.
        for entry in material {
            for note in store.notes(forChapter: entry.chapter.id) {
                if let topic = note.detectedTopics.first(where: { $0.lowercased().contains(raw) || raw.contains($0.lowercased()) }) {
                    return (entry.subject, entry.chapter, topic)
                }
                if note.title.lowercased().contains(raw) || raw.contains(note.title.lowercased()) { return (entry.subject, entry.chapter, nil) }
            }
            let title = entry.chapter.title.lowercased()
            if title.contains(raw) || raw.contains(title) { return (entry.subject, entry.chapter, nil) }
        }

        // 2. The notes themselves: the chapter whose text best answers the topic.
        var best: (entry: (subject: SubjectItem, chapter: ChapterItem), score: Double)?
        for entry in material {
            let text = store.combinedNotesText(forChapter: entry.chapter.id)
            let found = NotesRetriever.search(raw, in: NotesRetriever.passages(from: text, chapterTitle: entry.chapter.title), limit: 1)
            guard found.coverage >= 0.5, let top = found.matches.first else { continue }
            if top.score > (best?.score ?? 0) { best = (entry, top.score) }
        }
        if let best { return (best.entry.subject, best.entry.chapter, raw.capitalized) }

        // 3. Catalogue titles, so the student is told to import material for a chapter they named.
        let subjects = store.activeSubjects.isEmpty
            ? SubjectCatalogue.allAvailableSubjects(for: store.studentClass, stream: store.selectedStream)
            : store.activeSubjects
        let pool = subjects + SubjectCatalogue.allAvailableSubjects(for: store.studentClass, stream: store.selectedStream)
            .filter { cat in !subjects.contains(where: { $0.id == cat.id }) }
        for subject in pool {
            for book in store.books(for: subject) {
                if let chapter = book.chapters.first(where: { $0.title.lowercased().contains(raw) || raw.contains($0.title.lowercased()) }) {
                    ensureSubjectActive(subject, in: store)
                    return (subject, chapter, chapter.topics.first?.title)
                }
                for chapter in book.chapters {
                    if let topic = chapter.topics.first(where: { $0.title.lowercased().contains(raw) || raw.contains($0.title.lowercased()) }) {
                        ensureSubjectActive(subject, in: store)
                        return (subject, chapter, topic.title)
                    }
                }
            }
        }
        // A subject name ("Science") means the newest chapter with notes in that subject.
        if let entry = material.first(where: { $0.subject.name.lowercased().contains(raw) || raw.contains($0.subject.name.lowercased()) }) {
            return (entry.subject, entry.chapter, nil)
        }
        return nil
    }

    @MainActor
    static func ensureSubjectActive(_ subject: SubjectItem, in store: AppStore) {
        if !store.selectedSubjectIDs.contains(subject.id) {
            store.addSubjects([subject.id])
        }
    }

    @MainActor
    static func ensureSubjectByName(_ name: String, in store: AppStore) -> SubjectItem? {
        let lower = name.lowercased()
        if let active = store.activeSubjects.first(where: { $0.name.lowercased().contains(lower) || lower.contains($0.name.lowercased()) }) {
            return active
        }
        let allCatalog = SubjectCatalogue.allAvailableSubjects(for: store.studentClass, stream: store.selectedStream)
        if let catalogMatch = allCatalog.first(where: { $0.name.lowercased().contains(lower) || lower.contains($0.name.lowercased()) }) {
            store.addSubjects([catalogMatch.id])
            return catalogMatch
        }
        return nil
    }

    @MainActor
    static func generateQuizQuestions(
        chapter: ChapterItem,
        topicQuery: String?,
        count: Int,
        harder: Bool,
        store: AppStore
    ) -> [QuizQuestionItem] {
        var remaining = max(0, count)
        var questions: [QuizQuestionItem] = []
        for note in store.notes(forChapter: chapter.id) where remaining > 0 {
            let generated = UploadedStudyContent.quiz(chapter: chapter, text: note.extractedText, count: remaining, topicQuery: topicQuery, harder: harder)
            questions += generated.map { question in
                var linked = question
                linked.sourceDocumentID = note.id
                return linked
            }
            remaining -= generated.count
        }
        return questions
    }

    @MainActor
    static func buildShortRevisionPlan(minutes: Int, store: AppStore) -> ShortRevisionRecommendation? {
        let subjects = store.activeSubjects.isEmpty
            ? SubjectCatalogue.allAvailableSubjects(for: store.studentClass, stream: store.selectedStream)
            : store.activeSubjects

        let dueCount = store.dueFlashcardCount(on: Date())
        let qCount = max(3, min(6, minutes / 2))

        // Prefer weakest studied subject or Science/Life Processes (Photosynthesis) for rich POC demo
        let sortedSubjects = subjects.sorted { store.readinessPercentage(for: $0) < store.readinessPercentage(for: $1) }
        for targetSubj in sortedSubjects {
            let books = store.books(for: targetSubj)
            let chapters = books.flatMap(\.chapters).filter { store.hasImportedMaterial(forChapter: $0.id) }
            let targetChapter = chapters.first
            if let ch = targetChapter {
                let score = store.recallScore(for: targetSubj)
                let reason = dueCount > 0
                    ? "You have \(dueCount) cards due today and \(ch.title) fits neatly in \(minutes) minutes."
                    : "\(ch.title) in \(targetSubj.name) currently has \(score)% recall — ideal for a focused \(minutes)-minute drill."
                return ShortRevisionRecommendation(
                    subject: targetSubj,
                    chapter: ch,
                    reason: reason,
                    dueCount: dueCount,
                    suggestedQuestionCount: qCount
                )
            }
        }
        return nil
    }

    @MainActor
    static func weakTopicsReport(in store: AppStore) -> String {
        let weakRecords = store.studiedTopics.filter { $0.recallScore < 75 }
        if !weakRecords.isEmpty {
            let items = weakRecords.prefix(3).map { "\($0.chapterTitle) (\($0.recallScore)%)" }.joined(separator: ", ")
            return "Your weak topics right now are \(items). Say \"Start quiz on \(weakRecords[0].chapterTitle)\" to drill them."
        }
        let lowReadiness = store.activeSubjects.filter { store.readinessPercentage(for: $0) < 40 }
        if !lowReadiness.isEmpty {
            let names = lowReadiness.map { "\($0.name) (\(store.readinessPercentage(for: $0))%)" }.joined(separator: ", ")
            return "You haven't revised much yet in \(names). Import notes for the topics you want to practice."
        }
        return "Great job — all your studied subjects are above 75% recall! You can challenge yourself with a harder quiz anytime."
    }

    @MainActor
    static func subjectProgressReport(in store: AppStore) -> String {
        guard !store.activeSubjects.isEmpty else {
            return "No subjects are added yet. Open Library to add your CBSE subjects."
        }
        let breakdown = store.activeSubjects.map { subj in
            "\(subj.name): \(store.readinessPercentage(for: subj))% readiness"
        }.joined(separator: ", ")
        return "Here is your subject progress: \(breakdown). Overall topics revised: \(store.topicsRevisedCount)."
    }

    @MainActor
    static func dueReviewsReport(in store: AppStore) -> String {
        let dueTopics = store.scheduledTopics(on: Date())
        if !dueTopics.isEmpty {
            let names = dueTopics.prefix(3).map(\.topicTitle).joined(separator: ", ")
            return "You have \(dueTopics.count) topic\(dueTopics.count == 1 ? "" : "s") scheduled today: \(names). Say \"Flashcards for \(dueTopics[0].topicTitle)\" to start revising."
        }
        let totalTopics = store.topicSchedules.count
        if totalTopics > 0 {
            return "All \(totalTopics) scheduled topics are caught up for today! You can check upcoming revision dates on Home or practice early."
        }
        return "No topics are scheduled yet. Import notes in Library to create your topic revision schedule."
    }

    @MainActor
    static func explainTopic(
        query: String?,
        chapter: ChapterItem?,
        store: AppStore
    ) async -> (explanation: String, topicName: String) {
        let targetTopic = query ?? store.voiceSelectedTopicTitle ?? chapter?.title ?? "Uploaded material"
        let contextNotes = chapter.map { store.combinedNotesText(forChapter: $0.id) } ?? ""
        let response = await AppleIntelligenceService.answerStudyQuestion(
            question: "Explain \(targetTopic) simply and clearly for a Class 10 CBSE student with key exam points.",
            chapterTitle: chapter?.title ?? targetTopic,
            notesContext: contextNotes
        )
        return (response.answer, targetTopic)
    }

    static func matchSpokenAnswerToOptionIndex(spoken: String, options: [String]) -> Int? {
        let lower = spoken.lowercased()
        let words = Set(
            lower.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
                .filter { $0.count >= 3 }
        )
        guard !words.isEmpty else { return nil }

        var bestIndex: Int?
        var bestScore = 0
        for (idx, opt) in options.enumerated() {
            let optLower = opt.lowercased()
            let score = words.reduce(0) { $0 + (optLower.contains($1) ? 1 : 0) }
            if score > bestScore {
                bestScore = score
                bestIndex = idx
            }
        }
        return bestScore > 0 ? bestIndex : nil
    }

    static func evaluateSpokenFlashcardAnswer(spoken: String, card: FlashcardItem) -> FlashcardAnswerEvaluation {
        let lower = spoken.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let unsurePhrases = ["i don't know", "don't know", "not sure", "no idea", "skip", "pass", "forgot"]
        if lower.isEmpty || unsurePhrases.contains(where: { lower.contains($0) }) {
            return FlashcardAnswerEvaluation(
                verdict: .incorrect,
                spokenFeedback: "No worries! Here is the answer: \(card.answer). Let's mark this as Again so you get another round with it.",
                matchPercentage: 0
            )
        }

        let stopWords: Set<String> = [
            "the", "and", "that", "this", "with", "from", "into", "during", "which",
            "what", "when", "where", "about", "they", "their", "there", "have", "been",
            "were", "also", "used", "called", "known", "process", "between", "under"
        ]
        func keywords(in text: String) -> Set<String> {
            Set(
                text.lowercased()
                    .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                    .map(String.init)
                    .filter { $0.count >= 3 && !stopWords.contains($0) }
            )
        }

        let spokenTokens = keywords(in: spoken)
        let answerTokens = keywords(in: card.answer)
        let overlapCount = answerTokens.filter { target in
            spokenTokens.contains(where: { $0 == target || $0.contains(target) || target.contains($0) })
        }.count
        let pct = answerTokens.isEmpty ? 0 : Int(round((Double(overlapCount) / Double(answerTokens.count)) * 100))

        // Check individual key points to see if the student missed an important exam point
        var missingKeyPoint: String?
        var matchedKeyPoints = 0
        for kp in card.keyPoints {
            let kpTokens = keywords(in: kp)
            let hit = kpTokens.contains { target in
                spokenTokens.contains(where: { $0 == target || $0.contains(target) || target.contains($0) })
            }
            if hit {
                matchedKeyPoints += 1
            } else if missingKeyPoint == nil {
                missingKeyPoint = kp
            }
        }

        // Easy is the longest interval, so it needs a complete answer given with confidence: nearly all of the
        // answer's terms, every key point, and no hedging. Anything weaker but still correct is Medium.
        let hedges = ["i think", "maybe", "not sure", "probably", "i guess", "might be", "something like"]
        let confident = !hedges.contains { lower.contains($0) }
        let hasAllKeyPoints = card.keyPoints.isEmpty || matchedKeyPoints == card.keyPoints.count
        if pct >= 85 && hasAllKeyPoints && confident {
            return FlashcardAnswerEvaluation(
                verdict: .correct(isStrong: true),
                spokenFeedback: "Spot on — marking Easy! \(card.answer).",
                matchPercentage: max(pct, 85)
            )
        } else if pct >= 45 || (overlapCount >= 2 && hasAllKeyPoints) {
            return FlashcardAnswerEvaluation(
                verdict: .correct(isStrong: false),
                spokenFeedback: "Good — marking Medium. \(card.answer).",
                matchPercentage: max(pct, 68)
            )
        } else if pct >= 18 || overlapCount >= 1 || matchedKeyPoints > 0 {
            let missing = missingKeyPoint ?? "the complete definition"
            return FlashcardAnswerEvaluation(
                verdict: .lags(missingPoint: missing),
                spokenFeedback: "Almost there, marking Hard. The answer is: \(card.answer).",
                matchPercentage: max(pct, 40)
            )
        } else {
            return FlashcardAnswerEvaluation(
                verdict: .incorrect,
                spokenFeedback: "Not quite — marking Again so we repeat it. The answer is: \(card.answer).",
                matchPercentage: pct
            )
        }
    }
}
