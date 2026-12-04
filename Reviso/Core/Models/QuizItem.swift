import Foundation

struct QuizItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var question: String
    var choices: [String]
    var correctAnswerIndex: Int
}
