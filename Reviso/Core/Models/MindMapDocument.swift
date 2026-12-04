import Foundation

struct MindMapDocument: Identifiable, Codable, Equatable, Sendable {
    struct Node: Identifiable, Codable, Equatable, Sendable {
        var id: UUID = UUID()
        var title: String
        var children: [Node] = []
    }

    var id: UUID = UUID()
    var chapterID: ChapterItem.ID
    var root: Node
}
