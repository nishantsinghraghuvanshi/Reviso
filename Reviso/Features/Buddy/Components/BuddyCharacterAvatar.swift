import AVFoundation
import SwiftUI

struct BuddyCharacterAvatar: View {
    let isListening: Bool
    let isSpeaking: Bool
    let isProcessing: Bool
    var size: CGFloat = 52

    @State private var blink = false
    @State private var floatOffset: CGFloat = 0
    @State private var auraAngle: Double = 0
    @State private var mouthOpen = false

    var body: some View {
        ZStack {
            // Soft Iridescent Aurora Halo
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color.appPrimaryDeep.opacity(0.55),
                            Color(red: 0.28, green: 0.62, blue: 0.98).opacity(0.5),
                            Color(red: 0.78, green: 0.36, blue: 0.96).opacity(0.55),
                            Color.appPrimaryDeep.opacity(0.55)
                        ],
                        center: .center
                    )
                )
                .frame(width: size * 1.18, height: size * 1.18)
                .rotationEffect(.degrees(auraAngle))
                .blur(radius: size * 0.1)
                .scaleEffect(isListening || isSpeaking ? 1.08 : 0.96)

            // Outer Buddy Head Sphere
            Circle()
                .fill(
                    LinearGradient(
                        colors: isListening
                            ? [Color(red: 0.92, green: 0.25, blue: 0.45), Color.appPrimaryDeep]
                            : [Color(red: 0.43, green: 0.36, blue: 0.98), Color(red: 0.22, green: 0.50, blue: 0.96)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .shadow(color: Color.appPrimaryDeep.opacity(0.28), radius: 8, x: 0, y: 4)

            // Cute Glass Face Visor
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.18).opacity(0.88))
                .frame(width: size * 0.72, height: size * 0.46)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                )

            // Expressive Eyes & Mouth Inside Visor
            VStack(spacing: size * 0.06) {
                HStack(spacing: size * 0.16) {
                    eyeView
                    eyeView
                }

                // Friendly Smile / Speaking Waveform Mouth
                if isSpeaking {
                    Capsule()
                        .fill(Color(red: 0.52, green: 0.88, blue: 1.0))
                        .frame(width: size * 0.18, height: mouthOpen ? size * 0.09 : size * 0.04)
                } else if isListening {
                    Circle()
                        .stroke(Color(red: 1.0, green: 0.65, blue: 0.72), lineWidth: 1.5)
                        .frame(width: size * 0.11, height: size * 0.11)
                } else {
                    Capsule()
                        .fill(Color.white.opacity(0.75))
                        .frame(width: size * 0.16, height: size * 0.035)
                }
            }
        }
        .offset(y: floatOffset)
        .onAppear {
            withAnimation(.linear(duration: 7).repeatForever(autoreverses: false)) {
                auraAngle = 360
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                floatOffset = -2.5
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.2))
                withAnimation(.easeInOut(duration: 0.12)) { blink = true }
                try? await Task.sleep(for: .milliseconds(140))
                withAnimation(.easeInOut(duration: 0.12)) { blink = false }
            }
        }
        .task(id: isSpeaking) {
            guard isSpeaking else {
                mouthOpen = false
                return
            }
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.16)) { mouthOpen.toggle() }
                try? await Task.sleep(for: .milliseconds(180))
            }
        }
    }

    private var eyeView: some View {
        let eyeTint: Color = isListening
            ? Color(red: 1.0, green: 0.75, blue: 0.80)
            : (isProcessing ? Color(red: 0.99, green: 0.85, blue: 0.45) : Color(red: 0.56, green: 0.92, blue: 1.0))

        return RoundedRectangle(cornerRadius: size * 0.06, style: .continuous)
            .fill(eyeTint)
            .frame(
                width: size * 0.10,
                height: blink ? size * 0.02 : (isListening ? size * 0.14 : size * 0.11)
            )
            .shadow(color: eyeTint.opacity(0.8), radius: 3)
    }
}
