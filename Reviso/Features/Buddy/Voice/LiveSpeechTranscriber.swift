import AVFoundation
import Foundation
import Observation
import Speech

@Observable
@MainActor
final class LiveSpeechTranscriber {
    var transcript: String = ""
    var isListening: Bool = false
    var statusMessage: String = "Speak aloud or type key ideas below"
    var permissionDenied: Bool = false

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func startListening() {
        stopListening()
        permissionDenied = false

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor in
                guard let self else { return }
                guard authStatus == .authorized else {
                    self.permissionDenied = true
                    self.statusMessage = "Speech recognition unavailable — you can type your answer below."
                    self.isListening = false
                    return
                }
                await self.requestMicAndBeginSession()
            }
        }
    }

    private func requestMicAndBeginSession() async {
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            permissionDenied = true
            statusMessage = "Microphone access unavailable — type or paste your answer below."
            isListening = false
            return
        }

        guard let recognizer, recognizer.isAvailable else {
            statusMessage = "On-device speech recognizer unavailable on this device — type below."
            isListening = false
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let engine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }

            let inputNode = engine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0 else {
                statusMessage = "No active microphone input detected (Simulator) — type your explanation below."
                isListening = false
                return
            }

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
            }

            engine.prepare()
            try engine.start()

            self.audioEngine = engine
            self.recognitionRequest = request
            self.isListening = true
            self.statusMessage = "Listening on-device..."

            self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || (result?.isFinal == true) {
                        if error != nil && self.transcript.isEmpty {
                            self.statusMessage = "Speak clearly or type your explanation below."
                        }
                    }
                }
            }
        } catch {
            statusMessage = "Audio capture unavailable here — type your answer directly."
            isListening = false
        }
    }

    func stopListening() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
    }

    func reset() {
        stopListening()
        transcript = ""
    }
}
