import Foundation
import SwiftUI

extension AppStore {

    func books(for subject: SubjectItem) -> [BookItem] {
        SubjectCatalogue.books(for: subject, studentClass: studentClass)
    }

    func totalChapterCount(for subject: SubjectItem) -> Int {
        books(for: subject).reduce(0) { $0 + $1.chapters.count }
    }


    func isReadable(_ note: StudyNoteDocument) -> Bool {
        let length = note.extractedText.utf8.count
        if let hit = readableCache[note.id], hit.length == length { return hit.readable }
        let value = UploadedStudyContent.isReadable(note.extractedText)
        readableCache[note.id] = (length, value)
        return value
    }

    func notes(forChapter id: String) -> [StudyNoteDocument] {
        savedNotes.filter { $0.chapterID == id && isReadable($0) }
    }

    func hasImportedMaterial(forChapter id: String) -> Bool {
        !notes(forChapter: id).isEmpty
    }

    func combinedNotesText(forChapter id: String) -> String {
        notes(forChapter: id)
            .map(\.extractedText)
            .joined(separator: "\n\n")
    }

    func quizzes(forChapter id: String) -> [QuizQuestionItem] {
        let sourceIDs = Set(notes(forChapter: id).map(\.id))
        return savedQuizzes.filter { $0.chapterID == id && $0.generationVersion != 0 && $0.sourceDocumentID.map(sourceIDs.contains) == true }
    }

    func notesCount(forBook book: BookItem) -> Int {
        let ids = Set(book.chapters.map(\.id))
        return book.chapters.filter { ids.contains($0.id) }.reduce(0) { $0 + notes(forChapter: $1.id).count }
    }

    func mindMaps(forChapter id: String) -> [MindMapDocument] {
        savedMindMaps.filter { $0.chapterID == id && sourceNote(for: $0) != nil }
    }

    func sourceNote(for map: MindMapDocument) -> StudyNoteDocument? {
        let notes = notes(forChapter: map.chapterID)
        if let id = map.sourceDocumentID { return notes.first { $0.id == id } }
        // Maps saved before source IDs were introduced still open their existing notes.
        return notes.first { $0.title == map.sourceDocumentName }
    }

    func mindMapsCount(forBook book: BookItem) -> Int {
        let ids = Set(book.chapters.map(\.id))
        return savedMindMaps.filter { ids.contains($0.chapterID) && sourceNote(for: $0) != nil }.count
    }

    func flashcards(forChapter id: String) -> [FlashcardItem] {
        let sourceIDs = Set(notes(forChapter: id).map(\.id))
        return savedFlashcards.filter { $0.chapterID == id && $0.generationVersion != 0 && $0.sourceDocumentID.map(sourceIDs.contains) == true }
    }

    func flashcardsCount(forBook book: BookItem) -> Int {
        let ids = Set(book.chapters.map(\.id))
        return book.chapters.filter { ids.contains($0.id) }.reduce(0) { $0 + flashcards(forChapter: $1.id).count }
    }

    func dueFlashcards(on date: Date) -> [FlashcardItem] {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(date)
        let endOfDay = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: calendar.startOfDay(for: date)) ?? date
        let readableSources = Set(savedNotes.filter { isReadable($0) }.map(\.id))
        return savedFlashcards.filter { card in
            guard card.generationVersion != 0 else { return false }
            guard let source = card.sourceDocumentID, readableSources.contains(source) else { return false }
            guard let next = card.nextReviewAt else {
                return isToday && card.lastReviewedAt == nil
            }
            if isToday {
                return next <= endOfDay
            }
            return calendar.isDate(next, inSameDayAs: date)
        }
    }

    func dueFlashcardCount(on date: Date) -> Int {
        dueFlashcards(on: date).count
    }

    func chapterLocation(forChapterID chapterID: String) -> (subject: SubjectItem, book: BookItem, chapter: ChapterItem)? {
        let allSubjects = SubjectCatalogue.allAvailableSubjects(for: studentClass, stream: selectedStream)
        for subject in allSubjects {
            for book in books(for: subject) {
                if let chapter = book.chapters.first(where: { $0.id == chapterID }) {
                    return (subject, book, chapter)
                }
            }
        }
        return nil
    }

    func scheduledTopics(on date: Date) -> [TopicScheduleItem] {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(date)
        let endOfDay = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: calendar.startOfDay(for: date)) ?? date
        return topicSchedules.filter { item in
            guard hasImportedMaterial(forChapter: item.chapterID) else { return false }
            if isToday {
                return item.nextReviewAt <= endOfDay
            }
            return calendar.isDate(item.nextReviewAt, inSameDayAs: date)
        }
    }

    func dueTopicCount(on date: Date) -> Int {
        scheduledTopics(on: date).count
    }

    /// Cards for a scheduled topic, built by the same deck logic as Practice (and saved, so ratings are kept).
    func cards(forScheduledTopic item: TopicScheduleItem) -> [FlashcardItem] {
        guard let location = chapterLocation(forChapterID: item.chapterID) else { return flashcards(forChapter: item.chapterID) }
        let narrowed = item.topicTitle.caseInsensitiveCompare(item.chapterTitle) == .orderedSame ? [] : [item.topicTitle]
        let deck = prepareFlashcardDeck(chapters: [location.chapter], topics: narrowed, count: 15)
        return deck.isEmpty ? flashcards(forChapter: item.chapterID) : deck
    }

    @MainActor
    func quizQuestions(forScheduledTopic item: TopicScheduleItem) -> [QuizQuestionItem] {
        guard let location = chapterLocation(forChapterID: item.chapterID) else { return [] }
        return LearningService.generateQuizQuestions(
            chapter: location.chapter,
            topicQuery: item.topicTitle == item.chapterTitle ? nil : item.topicTitle,
            count: 8,
            harder: false,
            store: self
        )
    }

    func syncTopicSchedules() {
        let validChapterIDs = Set(savedNotes.filter { isReadable($0) }.map(\.chapterID))
        var updated = topicSchedules.filter { validChapterIDs.contains($0.chapterID) }
        var existingIDs = Set(updated.map(\.id))

        for chapterID in validChapterIDs.sorted() {
            let location = chapterLocation(forChapterID: chapterID)
            let subjectID = location?.subject.id ?? "study"
            let subjectName = location?.subject.name ?? "Study"
            let chapterTitle = location?.chapter.title ?? notes(forChapter: chapterID).first?.title ?? "Chapter"
            let chapterCards = flashcards(forChapter: chapterID)
            let noteTopics = notes(forChapter: chapterID).flatMap(\.detectedTopics)
            let cardTopics = chapterCards.map(\.topicTitle)
            var candidateTopics = DocumentTopicExtractor.uniqueTopics(cardTopics + noteTopics)
                .filter { $0.caseInsensitiveCompare("Uploaded material") != .orderedSame }
            if candidateTopics.isEmpty {
                candidateTopics = [chapterTitle]
            }
            for topicTitle in candidateTopics.prefix(8) {
                let scheduleID = "\(chapterID)::\(topicTitle.lowercased())"
                guard !existingIDs.contains(scheduleID) else { continue }
                existingIDs.insert(scheduleID)
                let matchingCards = chapterCards.filter {
                    $0.topicTitle.caseInsensitiveCompare(topicTitle) == .orderedSame
                }
                let earliestCardDate = matchingCards.compactMap(\.nextReviewAt).min()
                let hasReviewedCard = matchingCards.contains { $0.lastReviewedAt != nil }
                let initialDate = (hasReviewedCard ? earliestCardDate : nil) ?? Date()
                updated.append(TopicScheduleItem(
                    chapterID: chapterID,
                    subjectID: subjectID,
                    subjectName: subjectName,
                    chapterTitle: chapterTitle,
                    topicTitle: topicTitle,
                    repetitions: hasReviewedCard ? 1 : 0,
                    stabilityDays: 1,
                    lastRecallScore: nil,
                    lastStudiedAt: hasReviewedCard ? Date() : nil,
                    nextReviewAt: initialDate
                ))
            }
        }
        topicSchedules = updated
    }


}
