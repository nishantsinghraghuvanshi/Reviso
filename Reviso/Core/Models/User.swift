import Foundation

struct User: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var displayName: String
}
