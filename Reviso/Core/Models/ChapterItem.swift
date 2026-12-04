import Foundation

struct ChapterItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var notes: String = ""
    var flashcards: [FlashcardItem] = []
}
