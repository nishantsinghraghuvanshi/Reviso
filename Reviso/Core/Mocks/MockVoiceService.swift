@MainActor
final class MockVoiceService: VoiceServiceProtocol {
    private(set) var spokenMessages: [String] = []
    private(set) var stopCount = 0

    func speak(_ text: String) {
        spokenMessages.append(text)
    }

    func stopSpeaking() {
        stopCount += 1
    }
}
