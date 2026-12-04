protocol AIServiceProtocol: Sendable {
    var isAvailable: Bool { get }
    func generateText(prompt: String) async throws -> String
}
