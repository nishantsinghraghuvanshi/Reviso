@MainActor
protocol VoiceServiceProtocol {
    func speak(_ text: String)
    func stopSpeaking()
}
