struct MockAIService: AIServiceProtocol {
    let response: Result<String, any Error>
    var isAvailable = true

    enum MockError: Error {
        case unavailable
    }

    func generateText(prompt: String) async throws -> String {
        guard isAvailable else { throw MockError.unavailable }
        return try response.get()
    }
}
