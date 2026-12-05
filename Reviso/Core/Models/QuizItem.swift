import Foundation
import SwiftUI

struct QuizQuestionItem: Identifiable, Hashable, Codable {
    let id: UUID
    let chapterID: String
    let topicTitle: String
    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    var sourceDocumentID: UUID? = nil
    var generationVersion: Int? = nil
}

struct ExplainKeyIdea: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let keywords: [String]
}

struct SuggestedCardTemplate: Identifiable, Hashable, Codable {
    let id: String
    let label: String
    let question: String
    let answer: String
    let keyPoints: [String]
}

struct ExplainPromptItem: Identifiable, Hashable, Codable {
    let id: UUID
    let chapterID: String
    let topicTitle: String
    let question: String
    let keyIdeas: [ExplainKeyIdea]
    let sampleSummary: String
    let suggestedCards: [SuggestedCardTemplate]
    var sourceDocumentID: UUID? = nil
    var generationVersion: Int? = nil
}
