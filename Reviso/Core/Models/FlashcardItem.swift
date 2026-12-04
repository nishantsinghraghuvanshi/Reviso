import Foundation

struct FlashcardItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var question: String
    var answer: String
}
