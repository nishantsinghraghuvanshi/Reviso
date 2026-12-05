import Foundation
import NaturalLanguage

enum UploadedStudyError: LocalizedError {
    case materialRequired, insufficientContent
    var errorDescription: String? {
        switch self {
        case .materialRequired: "Import readable material for this chapter first. Study content is created only from your uploaded material."
        case .insufficientContent: "The uploaded material does not contain enough readable information for this activity. Import more material or a clearer scan."
        }
    }
}

/// Shared source requirement and extractive question generation. Never supplies syllabus facts.
enum UploadedStudyContent {
    static let importMessage = UploadedStudyError.materialRequired.localizedDescription

    static func isReadable(_ text: String) -> Bool {
        let clean = text.replacingOccurrences(of: #"\[\[Page \d+\]\]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholders = ["Imported PDF:", "Imported visual study image", "Scanned study material (", "Imported study photos"]
        let importedPlaceholder = clean.range(of: #"^Imported \d+ study photos"#, options: .regularExpression) != nil
        return clean.contains(where: \.isLetter) && !importedPlaceholder && !placeholders.contains { clean.hasPrefix($0) }
    }

    static func requireText(_ text: String?) throws -> String {
        guard let text, isReadable(text) else { throw UploadedStudyError.materialRequired }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func facts(in text: String, topicQuery: String? = nil) -> [String] {
        guard isReadable(text) else { return [] }
        let document = MindMapDocumentUnderstanding.read(text, title: "Source", chapterTitle: "")
        var sections = document.sections
        if let query = topicQuery, !query.isEmpty, query != "Uploaded material" {
            let matched = Set(sections.filter { DocumentTopicExtractor.isGrounded(query, in: $0.title + " " + $0.text) }.map(\.id))
            let byID = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0) })
            sections = sections.filter { section in
                if matched.contains(section.id) { return true }
                var parent = section.parentID
                var seen = Set<String>()
                while let id = parent, seen.insert(id).inserted {
                    if matched.contains(id) { return true }
                    parent = byID[id]?.parentID
                }
                return false
            }
        }
        var result: [String] = []
        var seen = Set<String>()
        for paragraph in sections.flatMap(\.paragraphs) {
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.string = paragraph
            var sentences: [String] = []
            tokenizer.enumerateTokens(in: paragraph.startIndex..<paragraph.endIndex) { range, _ in
                sentences.append(String(paragraph[range]).trimmingCharacters(in: .whitespacesAndNewlines))
                return true
            }
            if sentences.isEmpty { sentences = [paragraph] }
            for sentence in sentences where sentence.split(whereSeparator: \.isWhitespace).count >= 4 || MindMapDocumentUnderstanding.isFormula(sentence) {
                if !sentence.isEmpty, seen.insert(MindMapDocumentUnderstanding.key(sentence)).inserted { result.append(sentence) }
            }
        }
        return result
    }

    static func topics(in text: String, preferred: [String] = [], chapterTitle: String = "") -> [String] {
        let grounded = preferred.filter { DocumentTopicExtractor.isGrounded($0, in: text) }
        if !grounded.isEmpty { return DocumentTopicExtractor.uniqueTopics(grounded) }
        // Terms repeated anywhere in the document (and the chapter title's words) count as trusted vocabulary for every chunk.
        let known = DocumentTopicExtractor.repeatedTerms(in: text, adding: [chapterTitle])
        return DocumentTopicExtractor.uniqueTopics(DocumentTopicExtractor.chunks(from: text).flatMap { DocumentTopicExtractor.topics(in: $0, knownTerms: known) })
    }

    static func flashcards(chapter: ChapterItem, text: String, count: Int, preferredTopics: [String] = [], focus: FlashcardFocus = .balanced) -> [FlashcardItem] {
        StudyQuestionBuilder.flashcards(chapter: chapter, text: text, count: count, topics: preferredTopics, focus: focus)
    }

    static func quiz(chapter: ChapterItem, text: String, count: Int, topicQuery: String? = nil, harder: Bool = false) -> [QuizQuestionItem] {
        StudyQuestionBuilder.quiz(chapter: chapter, text: text, count: count, topicQuery: topicQuery, harder: harder)
    }

    static func explainPrompt(chapter: ChapterItem, text: String, sourceID: UUID, topicQuery: String? = nil) throws -> ExplainPromptItem {
        try StudyQuestionBuilder.explainPrompt(chapter: chapter, text: text, sourceID: sourceID, topicQuery: topicQuery)
    }
}
