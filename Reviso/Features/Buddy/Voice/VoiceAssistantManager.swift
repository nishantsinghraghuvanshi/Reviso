import AVFoundation

@MainActor
final class VoiceAssistantManager: VoiceServiceProtocol {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String) {
        synthesizer.speak(AVSpeechUtterance(string: text))
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}
