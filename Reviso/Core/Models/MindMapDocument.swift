import Foundation
import SwiftUI

struct MindMapSubtopic: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    var detail: String
}

struct MindMapBranch: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    var isIncluded: Bool = true
    var subtopics: [MindMapSubtopic]
}

struct MindMapDocument: Identifiable, Hashable, Codable {
    let id: UUID
    let chapterID: String
    var title: String
    var sourceDocumentName: String
    var rootConcept: String
    var branches: [MindMapBranch]
    let createdAt: Date
    // Optional fields keep maps saved before hierarchical maps fully decodable.
    var conceptTree: MindMapNode? = nil
    var generationNotes: [String]? = nil
    var sourceDocumentID: UUID? = nil
    var generationVersion: Int? = nil
}
