import Foundation
import SwiftUI

struct StudyNoteSection: Identifiable, Hashable, Codable {
    let id: String
    let heading: String
    let body: String
}

struct StudyNoteDocument: Identifiable, Hashable, Codable {
    let id: UUID
    let chapterID: String
    let title: String
    let sourceType: String
    let pageSummary: String
    let detectedTopics: [String]
    let sections: [StudyNoteSection]
    let importedAt: Date
    var extractedText: String = ""
    var localFileName: String? = nil
    var wordCount: Int = 0
    var generatedBy: String = "On-Device AI Analyzer"
}
