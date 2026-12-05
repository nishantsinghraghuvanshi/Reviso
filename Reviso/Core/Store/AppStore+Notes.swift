import Foundation
import SwiftUI

extension AppStore {


    func applyImportedStudyPack(
        for chapter: ChapterItem,
        title: String,
        sourceType: String,
        pageSummary: String,
        extractedText: String,
        localFileName: String?,
        wordCount: Int,
        pack: GeneratedStudyPackResult
    ) {
        guard UploadedStudyContent.isReadable(extractedText) else { return }
        let doc = StudyNoteDocument(
            id: UUID(),
            chapterID: chapter.id,
            title: title,
            sourceType: sourceType,
            pageSummary: pageSummary,
            detectedTopics: pack.detectedTopics,
            sections: pack.sections,
            importedAt: Date(),
            extractedText: extractedText,
            localFileName: localFileName,
            wordCount: wordCount,
            generatedBy: pack.engineLabel
        )
        savedNotes.insert(doc, at: 0)

        if !pack.mindMap.rootConcept.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var map = pack.mindMap
            map.sourceDocumentID = doc.id
            savedMindMaps.insert(map, at: 0)
        }
        if !pack.flashcards.isEmpty {
            appendGeneratedFlashcards(pack.flashcards, sourceDocumentID: doc.id)
        }
        if !pack.quizQuestions.isEmpty {
            savedQuizzes.append(contentsOf: pack.quizQuestions.filter { question in
                if question.generationVersion == 3 {
                    return !MindMapDocumentUnderstanding.tokens(question.explanation)
                        .intersection(MindMapDocumentUnderstanding.tokens(extractedText)).isEmpty
                }
                return StudyTextNormalizer.supports(question.explanation, in: extractedText)
            }.map { question in
                var linked = question
                linked.sourceDocumentID = doc.id
                return linked
            })
        }
        syncTopicSchedules()
    }

    func appendGeneratedFlashcards(_ cards: [FlashcardItem], sourceDocumentID: UUID? = nil) {
        var existingKeys = Set(
            savedFlashcards
                .filter { $0.generationVersion != 0 }
                .map { "\($0.chapterID)::\(MindMapDocumentUnderstanding.key($0.question))" }
        )
        var existingAnswers = Set(
            savedFlashcards
                .filter { $0.generationVersion != 0 }
                .map { "\($0.chapterID)::\(MindMapDocumentUnderstanding.key($0.answer))" }
        )
        let linked = cards.compactMap { card -> FlashcardItem? in
            let dedupKey = "\(card.chapterID)::\(MindMapDocumentUnderstanding.key(card.question))"
            let answerKey = "\(card.chapterID)::\(MindMapDocumentUnderstanding.key(card.answer))"
            guard !existingKeys.contains(dedupKey), !existingAnswers.contains(answerKey) else { return nil }
            let source = notes(forChapter: card.chapterID).first { note in
                guard sourceDocumentID == nil || note.id == sourceDocumentID else { return false }
                if card.generationVersion == 3 {
                    let textTokens = MindMapDocumentUnderstanding.tokens(note.extractedText)
                    return !MindMapDocumentUnderstanding.tokens(card.answer).intersection(textTokens).isEmpty
                }
                return StudyTextNormalizer.supports(card.answer, in: note.extractedText)
            }
            guard let source else { return nil }
            existingKeys.insert(dedupKey)
            existingAnswers.insert(answerKey)
            var result = card
            result.sourceDocumentID = source.id
            if result.nextReviewAt == nil && result.lastReviewedAt == nil {
                result.nextReviewAt = Date()
            }
            return result
        }
        savedFlashcards.append(contentsOf: linked)
        if !linked.isEmpty {
            syncTopicSchedules()
        }
    }

    func deleteNote(id: UUID) {
        if let doc = savedNotes.first(where: { $0.id == id }),
           let localURL = MaterialImportService.localFileURL(for: doc.localFileName) {
            try? FileManager.default.removeItem(at: localURL)
        }
        savedNotes.removeAll { $0.id == id }
        syncTopicSchedules()
    }

    func consumePendingSiriActionIfNeeded() {
        guard let raw = UserDefaults.standard.string(forKey: Keys.pendingSiriTarget),
              let target = SiriNavigationTarget(rawValue: raw) else {
            return
        }
        UserDefaults.standard.removeObject(forKey: Keys.pendingSiriTarget)
        handleSiriNavigation(target)
    }

    func handleSiriNavigation(_ target: SiriNavigationTarget) {
        guard isSignedIn && hasOnboarded else { return }
        switch target {
        case .home:
            selectedTab = .home
        case .library:
            openLibraryRoot()
        case .practiceFlashcards, .practiceQuiz, .explainItBack:
            selectedTab = .practice
        }
    }


}
