import Foundation
import SwiftUI

extension AppStore {

    func readinessPercentage(for subject: SubjectItem) -> Int {
        let matching = studiedTopics.filter { $0.subjectID == subject.id }
        guard !matching.isEmpty else { return 0 }
        let distinctChapters = Set(matching.map(\.chapterID)).count
        let total = max(totalChapterCount(for: subject), 1)
        let scoreFactor = Double(recallScore(for: subject)) / 100.0
        let coverage = Double(distinctChapters) / Double(total)
        return min(100, max(5, Int(round((coverage * 0.5 + scoreFactor * 0.5) * 100))))
    }

    /// The practice method to suggest for these chapters: the one practised least so far
    /// (ties go to the lower average recall, then to Flashcards, Quiz, Explain it).
    /// Readiness counts all three methods, so no single one is enough on its own.
    func recommendedPracticeFormat(forChapterIDs chapterIDs: Set<String>) -> PracticeFormat {
        let labels: [(PracticeFormat, [String])] = [
            (.flashcards, ["Flashcards"]),
            (.quiz, ["Quiz"]),
            (.explainIt, ["Explain It Back", "Explain it"])
        ]
        let records = studiedTopics.filter { chapterIDs.contains($0.chapterID) }
        func stats(_ names: [String]) -> (count: Int, average: Double) {
            let matching = records.filter { names.contains($0.modeLabel) }
            guard !matching.isEmpty else { return (0, 0) }
            return (matching.count, Double(matching.reduce(0) { $0 + $1.recallScore }) / Double(matching.count))
        }
        return labels.min { a, b in
            let x = stats(a.1), y = stats(b.1)
            if x.count != y.count { return x.count < y.count }
            return x.average < y.average
        }?.0 ?? .flashcards
    }

    func recallScore(for subject: SubjectItem) -> Int {
        let matching = studiedTopics.filter { $0.subjectID == subject.id }
        guard !matching.isEmpty else { return 0 }
        let total = matching.reduce(0) { $0 + $1.recallScore }
        return Int(round(Double(total) / Double(matching.count)))
    }


    func generateFlashcards(for chapter: ChapterItem, count: Int, focus: FlashcardFocus) {
        // "count" more cards: ask for existing + count so the generator reaches past the points already turned into cards.
        extendFlashcards(for: chapter, adding: count, focus: focus)
    }

    /// Adds up to `adding` new, distinct cards for a chapter. Returns how many were created.
    @discardableResult
    func extendFlashcards(for chapter: ChapterItem, adding: Int, topics: [String] = [], focus: FlashcardFocus = .balanced) -> Int {
        var needed = max(0, adding)
        var created = 0
        for note in notes(forChapter: chapter.id) where needed > 0 {
            let existing = flashcards(forChapter: chapter.id)
            let questionKeys = Set(existing.map { MindMapDocumentUnderstanding.key($0.question) })
            let answerKeys = Set(existing.map { MindMapDocumentUnderstanding.key($0.answer) })
            let generated = UploadedStudyContent.flashcards(chapter: chapter, text: note.extractedText, count: existing.count + needed + 12,
                                                           preferredTopics: topics, focus: focus)
            var seenQ = questionKeys, seenA = answerKeys
            let fresh = generated.filter {
                let q = MindMapDocumentUnderstanding.key($0.question), a = MindMapDocumentUnderstanding.key($0.answer)
                guard !seenQ.contains(q), !seenA.contains(a) else { return false }
                seenQ.insert(q); seenA.insert(a)
                return true
            }.prefix(needed)
            let before = flashcards(forChapter: chapter.id).count
            appendGeneratedFlashcards(Array(fresh), sourceDocumentID: note.id)
            let added = flashcards(forChapter: chapter.id).count - before
            created += added
            needed -= added
        }
        return created
    }

    /// The single place that builds a flashcard session: tops up missing cards from the uploaded notes, narrows to the
    /// chosen topics, then orders by the schedule (see DeckBuilder).
    func prepareFlashcardDeck(chapters: [ChapterItem], topics: [String] = [], topicQuery: String? = nil, count: Int,
                              includeUpcoming: Bool = true, now: Date = Date()) -> [FlashcardItem] {
        // A "topic" that is really the chapter's own name (or the placeholder) means the whole chapter, not a filter.
        let wholeChapterNames = Set(chapters.map { MindMapDocumentUnderstanding.key($0.title) } + ["uploaded material", "this chapter", "this topic"])
        let focusTopics = (topics + (topicQuery.map { [$0] } ?? []))
            .filter { !$0.isEmpty && !wholeChapterNames.contains(MindMapDocumentUnderstanding.key($0)) }
        func matches(_ card: FlashcardItem, using focus: [String]) -> Bool {
            focus.isEmpty || focus.contains { topic in
                card.topicTitle.caseInsensitiveCompare(topic) == .orderedSame
                    || DocumentTopicExtractor.isGrounded(topic, in: card.topicTitle + " " + card.question + " " + card.answer)
            }
        }
        func collect(_ focus: [String]) -> [FlashcardItem] {
            var pool: [FlashcardItem] = []
            for chapter in chapters where hasImportedMaterial(forChapter: chapter.id) {
                let scoped = flashcards(forChapter: chapter.id).filter { matches($0, using: focus) }
                if scoped.count < count {
                    extendFlashcards(for: chapter, adding: count - scoped.count, topics: focus)
                }
                pool += flashcards(forChapter: chapter.id).filter { matches($0, using: focus) }
            }
            return pool
        }
        var pool = collect(focusTopics)
        // A topic the cards do not mention must never leave the student with nothing: fall back to the whole chapter.
        if pool.isEmpty, !focusTopics.isEmpty { pool = collect([]) }
        return DeckBuilder.session(from: pool, limit: count, includeUpcoming: includeUpcoming, now: now)
    }

    func addCustomFlashcard(chapterID: String, topicTitle: String, question: String, answer: String, keyPoints: [String]) {
        guard let source = notes(forChapter: chapterID).first(where: { StudyTextNormalizer.supports(answer, in: $0.extractedText) }) else { return }
        // The same question or answer is never added twice to a chapter.
        let questionKey = MindMapDocumentUnderstanding.key(question), answerKey = MindMapDocumentUnderstanding.key(answer)
        guard !flashcards(forChapter: chapterID).contains(where: {
            MindMapDocumentUnderstanding.key($0.question) == questionKey || MindMapDocumentUnderstanding.key($0.answer) == answerKey
        }) else { return }
        let nextTint = flashcards(forChapter: chapterID).count % 4
        let card = FlashcardItem(
            id: UUID(),
            chapterID: chapterID,
            topicTitle: topicTitle,
            question: question,
            answer: answer,
            keyPoints: keyPoints,
            tintIndex: nextTint,
            sourceDocumentID: source.id,
            nextReviewAt: Date()
        )
        savedFlashcards.append(card)
        syncTopicSchedules()
    }

    /// Turns the questions a student got wrong into flashcards (their correct answer, the explanation as key point).
    /// Returns how many new cards were added; questions already covered by a card are skipped.
    @discardableResult
    func addFlashcardsFromQuizMistakes(_ questions: [QuizQuestionItem]) -> Int {
        var added = 0
        for question in questions where question.options.indices.contains(question.correctIndex) {
            let before = flashcards(forChapter: question.chapterID).count
            addCustomFlashcard(chapterID: question.chapterID, topicTitle: question.topicTitle, question: question.question,
                               answer: question.options[question.correctIndex],
                               keyPoints: question.explanation.isEmpty ? [] : [question.explanation])
            if flashcards(forChapter: question.chapterID).count > before { added += 1 }
        }
        return added
    }

    func updateFlashcard(_ card: FlashcardItem) {
        if let idx = savedFlashcards.firstIndex(where: { $0.id == card.id }) {
            savedFlashcards[idx] = card
        }
    }

    func deleteFlashcard(id: UUID) {
        savedFlashcards.removeAll { $0.id == id }
    }

    func reviewFlashcard(id: UUID, rating: ReviewRating, source: ReviewLogSource = .manual, at now: Date = Date()) {
        guard let idx = savedFlashcards.firstIndex(where: { $0.id == id }) else { return }
        let before = savedFlashcards[idx]
        let actualDays = before.lastReviewedAt.map { max(0, now.timeIntervalSince($0) / 86_400) }
        let scheduledDays: Double? = {
            guard let last = before.lastReviewedAt, let due = before.nextReviewAt else { return nil }
            return max(0, due.timeIntervalSince(last) / 86_400)
        }()
        let predicted = before.lastReviewedAt == nil ? nil : CardScheduler.retrievability(before.memory, at: now)
        SpacedRepetitionEngine.applyReview(to: &savedFlashcards[idx], rating: rating, at: now)
        reviewLogs.append(ReviewLog(id: UUID(), cardID: id, at: now, rating: rating, source: source,
                                    scheduledDays: scheduledDays, actualDays: actualDays, predictedRecall: predicted))
    }

    func saveMindMap(_ map: MindMapDocument) {
        guard sourceNote(for: map) != nil else { return }
        if let idx = savedMindMaps.firstIndex(where: { $0.id == map.id }) {
            savedMindMaps[idx] = map
        } else {
            savedMindMaps.insert(map, at: 0)
        }
    }

    func recordPracticeCompletion(
        subject: SubjectItem,
        chapter: ChapterItem,
        topicTitles: [String]? = nil,
        modeLabel: String,
        recallScore: Int,
        minutesSpent: Int
    ) {
        let displayTitle: String
        if let topicTitles, topicTitles.count == 1, let single = topicTitles.first,
           single.caseInsensitiveCompare(chapter.title) != .orderedSame {
            displayTitle = "\(chapter.title) · \(single)"
        } else {
            displayTitle = chapter.title
        }

        let record = StudiedTopicRecord(
            id: UUID(),
            subjectID: subject.id,
            subjectName: subject.name,
            chapterID: chapter.id,
            chapterTitle: displayTitle,
            modeLabel: modeLabel,
            studiedAt: Date(),
            recallScore: recallScore,
            minutesSpent: minutesSpent,
            topicNames: topicTitles?.filter { !$0.isEmpty }
        )
        studiedTopics.insert(record, at: 0)

        rollWeeklyMinutesIfNeeded()
        let weekdayIndex = (Calendar.current.component(.weekday, from: Date()) + 5) % 7
        if weeklyMinutes.indices.contains(weekdayIndex) {
            weeklyMinutes[weekdayIndex].minutes += minutesSpent
        }

        rescheduleStudiedTopics(chapterID: chapter.id, subject: subject, chapter: chapter, topicTitles: topicTitles, recallScore: recallScore)
    }

    private func rescheduleStudiedTopics(
        chapterID: String,
        subject: SubjectItem,
        chapter: ChapterItem,
        topicTitles: [String]?,
        recallScore: Int
    ) {
        syncTopicSchedules()
        let now = Date()
        let endOfToday = Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: Calendar.current.startOfDay(for: now)) ?? now
        let targets = Set((topicTitles ?? []).map { $0.lowercased() }.filter { !$0.isEmpty })

        var updatedAny = false
        for index in topicSchedules.indices where topicSchedules[index].chapterID == chapterID {
            let itemTitle = topicSchedules[index].topicTitle.lowercased()
            let matchesTarget = targets.isEmpty
                ? topicSchedules[index].nextReviewAt <= endOfToday
                : targets.contains(itemTitle) || targets.contains(chapter.title.lowercased())
            if matchesTarget {
                SpacedRepetitionEngine.scheduleTopic(&topicSchedules[index], recallScore: recallScore, at: now)
                updatedAny = true
            }
        }

        // If user studied a specific subtopic that wasn't yet in topicSchedules, create & schedule it forward.
        if !updatedAny, let firstTitle = topicTitles?.first, !firstTitle.isEmpty {
            var newItem = TopicScheduleItem(
                chapterID: chapterID,
                subjectID: subject.id,
                subjectName: subject.name,
                chapterTitle: chapter.title,
                topicTitle: firstTitle
            )
            SpacedRepetitionEngine.scheduleTopic(&newItem, recallScore: recallScore, at: now)
            topicSchedules.append(newItem)
        }
    }

    /// The weekly chart used to keep adding to "Mon", "Tue"... forever. It now starts from zero when a new calendar week begins.
    func rollWeeklyMinutesIfNeeded(now: Date = Date()) {
        let calendar = Calendar.current
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return }
        let key = "reviso.v3.weeklyMinutesWeekStart"
        let stored = UserDefaults.standard.object(forKey: key) as? Double
        if let stored, Date(timeIntervalSince1970: stored) == weekStart { return }
        if stored != nil { weeklyMinutes = Self.emptyWeek() }
        UserDefaults.standard.set(weekStart.timeIntervalSince1970, forKey: key)
    }


}
