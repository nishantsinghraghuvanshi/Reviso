import Foundation
import FoundationModels

struct AppleIntelligenceService: AIServiceProtocol {
    enum GenerationError: LocalizedError {
        case modelUnavailable

        var errorDescription: String? {
            switch self {
            case .modelUnavailable:
                "On-device text generation is unavailable."
            }
        }
    }

    var isAvailable: Bool {
        guard #available(iOS 26.0, *) else { return false }
        return SystemLanguageModel.default.isAvailable
    }

    func generateText(prompt: String) async throws -> String {
        guard #available(iOS 26.0, *), isAvailable else {
            throw GenerationError.modelUnavailable
        }

        let session = LanguageModelSession()
        let response = try await session.respond(to: prompt)
        return response.content
    }
}
