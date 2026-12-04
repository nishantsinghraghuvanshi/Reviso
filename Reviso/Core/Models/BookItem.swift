import Foundation

struct BookItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var chapters: [ChapterItem] = []
}
