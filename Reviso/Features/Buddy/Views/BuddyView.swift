import AVFoundation
import SwiftUI

struct StudyBuddyPanelView: View {
    @Environment(VoiceAssistantManager.self) private var voice
    @State private var typedCommand: String = ""
    @State private var wavePhase: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            panelHeader

            Divider().overlay(Color.appBorder)

            contextAndWaveformBar

            Divider().overlay(Color.appBorder)

            conversationScrollArea

            Divider().overlay(Color.appBorder)

            quickActionsStrip

            Divider().overlay(Color.appBorder)

            bottomControlsArea
        }
        .background(.regularMaterial)
        .overlay(
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 0.5),
            alignment: .leading
        )
        .task(id: voice.isListening || voice.isSpeaking || voice.isProcessing) {
            guard voice.isListening || voice.isSpeaking || voice.isProcessing else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                wavePhase += 0.48
            }
        }
    }

    // MARK: - Header with Cute Interactive Buddy Character

    private var panelHeader: some View {
        HStack(spacing: 14) {
            BuddyCharacterAvatar(
                isListening: voice.isListening,
                isSpeaking: voice.isSpeaking,
                isProcessing: voice.isProcessing,
                size: 48
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Study Buddy")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.appHeading)

                    Text(AppleIntelligenceService.isAppleIntelligenceAvailable ? "Apple Intelligence" : "On-device")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 7)
                        .frame(height: 19)
                        .background(Capsule().fill(Color.appPrimaryTint))
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(statusTitle)
                        .font(.appCaption(.medium))
                        .foregroundStyle(statusColor)
                }
            }

            Spacer()

            Menu {
                Button {
                    voice.toggleWakeWordMode()
                } label: {
                    Label(voice.isWakeWordEnabled ? "“Hey Buddy” wake: on" : "“Hey Buddy” wake: off", systemImage: voice.isWakeWordEnabled ? "checkmark.circle.fill" : "circle")
                }
                Divider()
                ForEach(voice.availableHumanVoices, id: \.identifier) { v in
                    Button {
                        voice.selectedVoiceIdentifier = v.identifier
                        voice.speak("Hi! I'm \(v.name), your Reviso Study Buddy.")
                    } label: {
                        HStack {
                            Text("\(v.name) (\(v.language))")
                            if voice.preferredNaturalVoice?.identifier == v.identifier {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "waveform.circle.fill")
                    .font(.appBody(.bold))
                    .foregroundStyle(Color.appPrimaryDeep)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.appPrimaryTint))
            }
            .accessibilityLabel("Choose Buddy Voice")

            Button {
                voice.toggleContinuousMode()
            } label: {
                Image(systemName: "infinity")
                    .font(.appCaption(.bold))
                    .foregroundStyle(voice.isContinuousMode ? .white : Color.appPrimaryDeep)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(voice.isContinuousMode ? Color.appPrimaryDeep : Color.appPrimaryTint))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle continuous listening")

            Button {
                voice.isHUDExpanded = false
            } label: {
                Image(systemName: "xmark")
                    .font(.appCaption(.bold))
                    .foregroundStyle(Color.appSecondaryText)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.appBackground))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Study Buddy")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: - Context Pill & Animated Waveform

    private var contextAndWaveformBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "scope")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.appPrimaryDeep)
                Text(voice.contextSnapshot.summaryLabel)
                    .font(.appCaption(.semibold))
                    .foregroundStyle(Color.appPrimaryDeep)
                    .lineLimit(1)
                Spacer()
                if voice.isDeepChatActive {
                    Button {
                        voice.submitSpokenOrTypedCommand("end deep chat")
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                            Text("Deep chat").font(.system(size: 10.5, weight: .bold))
                            Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(Color.accentColor))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("End deep chat")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(Color.appPrimaryTint))

            if voice.isListening || voice.isSpeaking || voice.isProcessing {
                HStack(spacing: 4) {
                    ForEach(0..<26, id: \.self) { idx in
                        let amp = (voice.isListening || voice.isSpeaking)
                            ? 6 + abs(sin(wavePhase + Double(idx) * 0.42)) * 20
                            : 8 + abs(cos(wavePhase + Double(idx) * 0.35)) * 8
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: voice.isListening
                                        ? [Color.appDestructive, Color.appPrimaryDeep]
                                        : [Color.appPrimaryDeep, Color(red: 0.23, green: 0.54, blue: 0.96)],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )
                            )
                            .frame(width: 3, height: amp)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
            }

            if !voice.liveTranscript.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Text("YOU:")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.appSecondaryText)
                    Text("\"\(voice.liveTranscript)\"")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.appHeading)
                        .lineLimit(2)
                }
            }

            if let notice = voice.micUnavailableNotice {
                Text(notice)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.appSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.appBackground.opacity(0.65))
    }

    // MARK: - Conversation Area

    private var conversationScrollArea: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(voice.conversationHistory) { msg in
                        chatBubble(msg)
                            .id(msg.id)
                    }
                }
                .padding(16)
            }
            .onChange(of: voice.conversationHistory.count) { _, _ in
                if let last = voice.conversationHistory.last {
                    withAnimation(.easeOut(duration: 0.25)) {
                        scrollProxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func chatBubble(_ msg: StudyBuddyChatMessage) -> some View {
        VStack(alignment: msg.isStudent ? .trailing : .leading, spacing: 8) {
            if !msg.isStudent && !msg.executedActions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(msg.executedActions, id: \.self) { action in
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color("RatingEasy"))
                            Text(action)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color.appPrimaryDeep)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.appPrimaryTint))
                    }
                }
            }

            HStack {
                if msg.isStudent { Spacer(minLength: 36) }

                Text(msg.text)
                    .font(.system(size: 13.5))
                    .foregroundStyle(msg.isStudent ? .white : Color.appHeading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(msg.isStudent ? Color.appPrimaryDeep : Color.appBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(msg.isStudent ? Color.clear : Color.appBorder, lineWidth: 1)
                    )

                if !msg.isStudent { Spacer(minLength: 18) }
            }

            // Interactive Study Method Selector
            if !msg.isStudent, let topic = msg.methodChoicesTopic {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CHOOSE HOW TO LEARN \(topic.uppercased())")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color.appPrimaryDeep)

                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                        spacing: 8
                    ) {
                        ForEach(StudyMethodChoice.allCases.filter { $0 != .aiChat }) { method in
                            methodButton(method: method, topic: topic)
                        }
                    }

                    Button {
                        voice.chooseStudyMethod(.aiChat, topic: topic)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.appBody(.bold))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("AI Deep Chat · Interactive Tutor")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text("Discuss concepts & go deeper with natural voice")
                                    .font(.system(size: 11))
                                    .opacity(0.9)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.appCaption(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.appPrimaryDeep, Color(red: 0.24, green: 0.49, blue: 0.96)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.appPrimaryTint.opacity(0.5)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.appPrimary.opacity(0.25), lineWidth: 1))
            }

            if !msg.isStudent && !msg.followUpSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(msg.followUpSuggestions, id: \.self) { chip in
                            Button {
                                voice.submitSpokenOrTypedCommand(chip)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkle")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text(chip)
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(Color.appPrimaryDeep)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(Capsule().fill(Color.appPrimaryTint))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: msg.isStudent ? .trailing : .leading)
    }

    private func methodButton(method: StudyMethodChoice, topic: String) -> some View {
        let accent: (bg: Color, iconTint: Color) = {
            switch method {
            case .flashcards: return (Color(red: 0.914, green: 0.965, blue: 0.93), Color("RatingEasy"))
            case .quiz: return (Color.appPrimaryTint, Color.appPrimaryDeep)
            case .explainIt: return (Color(red: 0.996, green: 0.96, blue: 0.86), Color("RatingHard"))
            case .summarize: return (Color(red: 0.905, green: 0.945, blue: 0.996), Color(red: 0.23, green: 0.51, blue: 0.96))
            case .aiChat: return (Color.appPrimaryTint, Color.appPrimaryDeep)
            }
        }()

        return Button {
            voice.chooseStudyMethod(method, topic: topic)
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(accent.bg)
                        .frame(width: 28, height: 28)
                    Image(systemName: method.iconName)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(accent.iconTint)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(method.rawValue)
                        .font(.appCaption(.bold))
                        .foregroundStyle(Color.appHeading)
                        .lineLimit(1)
                    Text(method.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.appSecondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 46)
            .surfaceCard(12)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4 Quick Actions

    private var quickActionsStrip: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
            spacing: 8
        ) {
            ForEach(StudyBuddyQuickAction.allCases) { quick in
                Button {
                    voice.runQuickAction(quick)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: quick.iconName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.appPrimaryDeep)
                        Text(quick.rawValue)
                            .font(.appCaption(.semibold))
                            .foregroundStyle(Color.appHeading)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.appPrimaryTint.opacity(0.6)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Bottom Mic + Audio Controls

    private var bottomControlsArea: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if voice.isListening {
                        voice.pauseListening()
                    } else {
                        voice.resumeListening()
                    }
                } label: {
                    Image(systemName: voice.isListening ? "pause.fill" : "play.fill")
                        .font(.appLabel(.bold))
                        .foregroundStyle(Color.appHeading)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.appBackground))
                        .overlay(Circle().stroke(Color.appBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    voice.toggleMicrophone()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: (voice.isListening && !voice.isStandbyWakeListening) ? "stop.fill" : "mic.fill")
                            .font(.appBody(.bold))
                        Text(voice.isListening ? "Stop Listening" : "Tap to Speak")
                            .font(.system(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(
                        Capsule()
                            .fill(
                                voice.isListening
                                ? LinearGradient(colors: [Color.appDestructive, Color(red: 0.9, green: 0.25, blue: 0.45)], startPoint: .leading, endPoint: .trailing)
                                : LinearGradient(colors: [Color.appPrimaryDeep, Color(red: 0.23, green: 0.49, blue: 0.96)], startPoint: .leading, endPoint: .trailing)
                            )
                    )
                }
                .buttonStyle(.plain)

                Button {
                    if voice.isSpeaking {
                        voice.stopSpeaking(resumeAfter: false)
                    } else {
                        voice.voiceFeedbackEnabled.toggle()
                    }
                } label: {
                    Image(systemName: voice.isSpeaking ? "speaker.slash.fill" : (voice.voiceFeedbackEnabled ? "speaker.wave.2.fill" : "speaker.slash"))
                        .font(.appLabel(.bold))
                        .foregroundStyle(voice.isSpeaking ? Color.appDestructive : (voice.voiceFeedbackEnabled ? Color.appPrimaryDeep : Color.appSecondaryText))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.appBackground))
                        .overlay(Circle().stroke(Color.appBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    voice.replayLastResponse()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.appLabel(.bold))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.appPrimaryTint))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                TextField("Ask any topic or question (e.g. Photosynthesis)…", text: $typedCommand)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.appBackground))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.appBorder, lineWidth: 1))
                    .onSubmit {
                        sendTypedCommand()
                    }

                Button {
                    sendTypedCommand()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.appPrimaryDeep)
                }
                .buttonStyle(.plain)
                .disabled(typedCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var statusTitle: String {
        if voice.isListening { return voice.isContinuousMode ? "Listening closely…" : "Listening to you…" }
        if voice.isProcessing { return "Thinking…" }
        if voice.isSpeaking { return "Speaking clearly…" }
        if voice.isPaused { return "Paused" }
        return "Ready to help you revise"
    }

    private var statusColor: Color {
        if voice.isListening { return Color.appDestructive }
        if voice.isSpeaking { return Color("RatingEasy") }
        if voice.isProcessing { return Color(red: 0.23, green: 0.51, blue: 0.96) }
        if voice.isPaused { return Color("RatingHard") }
        return Color.appPrimaryDeep
    }

    private func sendTypedCommand() {
        let cmd = typedCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        typedCommand = ""
        voice.submitSpokenOrTypedCommand(cmd)
    }
}
