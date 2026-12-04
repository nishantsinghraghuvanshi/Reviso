import Foundation

struct SubjectItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var books: [BookItem] = []
}
