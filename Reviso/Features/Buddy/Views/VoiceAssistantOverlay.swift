import AVFoundation
import SwiftUI

// MARK: - Expressive Animated Buddy Character Avatar

// MARK: - Study Buddy Right-Side Panel (Warm Interactive Tutor)

// MARK: - Floating Cute Study Buddy Launcher Pill

struct VoiceAssistantOverlay: View {
    @Environment(VoiceAssistantManager.self) private var voice

    var body: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(duration: 0.25)) {
                    voice.togglePanel()
                }
            } label: {
                HStack(spacing: 10) {
                    BuddyCharacterAvatar(
                        isListening: voice.isListening && !voice.isStandbyWakeListening,
                        isSpeaking: voice.isSpeaking,
                        isProcessing: voice.isProcessing,
                        size: 32
                    )

                    Text(voice.isStandbyWakeListening ? "Say “Hey Buddy”" : (voice.isListening ? "Listening…" : (voice.isSpeaking ? "Speaking…" : "Study Buddy")))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.appHeading)
                }
                .padding(.leading, 8)
                .padding(.trailing, 16)
                .frame(height: 50)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
            }
            .buttonStyle(.plain)

            Button {
                voice.toggleMicrophone()
            } label: {
                Image(systemName: (voice.isListening && !voice.isStandbyWakeListening) ? "stop.fill" : "mic.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill((voice.isListening && !voice.isStandbyWakeListening) ? Color.red : Color.appPrimaryDeep))
                    .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tap microphone to speak")
        }
        .padding(.trailing, 24)
        .padding(.bottom, 22)
    }
}
