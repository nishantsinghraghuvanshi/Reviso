import Combine
import PencilKit
import SwiftUI

struct ExplainItBackView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    let subjectName: String
    let subjectID: String
    let chapter: ChapterItem
    /// All questions for the topic. Only one is shown at a time; see `prompt`.
    let fullPrompt: ExplainPromptItem

    init(subjectName: String, subjectID: String, chapter: ChapterItem, prompt: ExplainPromptItem) {
        self.subjectName = subjectName
        self.subjectID = subjectID
        self.chapter = chapter
        self.fullPrompt = prompt
    }

    private enum Stage {
        case writing
        case speaking(skippedWriting: Bool)
        case result
    }

    @State private var stage: Stage = .writing
    @State private var canvasDrawing = PKDrawing()
    @State private var isEraser = false

    @State private var isRecording = true
    @State private var elapsedSeconds = 0
    @State private var spokenTranscript = ""
    @State private var wavePhase: Double = 0
    @State private var speechTranscriber = LiveSpeechTranscriber()

    @State private var isEvaluating = false
    @State private var coverageResults: [Bool] = []
    @State private var evaluationFeedback: String = ""
    @State private var usedAppleIntelligence = false
    @State private var selectedCardIDs: Set<String> = []
    @State private var savedCardsBanner = false
    @State private var step = 0
    @State private var outcomes: [Int: Bool] = [:]
    @State private var totalSeconds = 0
    @State private var usedPencil = false
    @State private var sessionRecorded = false

    private var stepCount: Int { max(1, min(fullPrompt.keyIdeas.count, fullPrompt.suggestedCards.count)) }
    private var isLastStep: Bool { step >= stepCount - 1 }

    /// The question currently being asked: one key idea, its question and its model answer.
    private var prompt: ExplainPromptItem {
        let i = min(step, stepCount - 1)
        guard fullPrompt.keyIdeas.indices.contains(i), fullPrompt.suggestedCards.indices.contains(i) else { return fullPrompt }
        let card = fullPrompt.suggestedCards[i]
        return ExplainPromptItem(
            id: fullPrompt.id, chapterID: fullPrompt.chapterID, topicTitle: fullPrompt.topicTitle,
            question: card.question, keyIdeas: [fullPrompt.keyIdeas[i]], sampleSummary: card.answer,
            suggestedCards: [card], sourceDocumentID: fullPrompt.sourceDocumentID, generationVersion: fullPrompt.generationVersion
        )
    }

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let waveTimer = Timer.publish(every: 0.14, on: .main, in: .common).autoconnect()

    private var hasDrawing: Bool {
        !canvasDrawing.strokes.isEmpty
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            switch stage {
            case .writing:
                writingStageView
            case .speaking(let skippedWriting):
                speakingStageView(skippedWriting: skippedWriting)
            case .result:
                resultStageView
            }
        }
        .onAppear {
            selectedCardIDs = Set(prompt.suggestedCards.map(\.id))
            syncVoiceContext()
            if voice.voiceGuidedSession || voice.isHUDExpanded || voice.isContinuousMode {
                voice.voiceGuidedSession = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    voice.speak("Explain It Back on \(chapter.title). Question 1 of \(stepCount). \(prompt.question) Write or sketch your thoughts, or say Start Speaking to explain aloud.")
                }
            }
        }
        .onChange(of: stageIndex) { _, _ in
            syncVoiceContext()
        }
        .onChange(of: voice.latestCommand) { _, envelope in
            guard let envelope else { return }
            switch envelope.action {
            case .readQuestion:
                voice.speak(prompt.question)
            case .startSpeaking:
                startSpeaking(skippedWriting: !hasDrawing, resetTimer: false)
            case .startWriting:
                speechTranscriber.stopListening()
                stage = .writing
            case .dictateText(let chunk):
                if spokenTranscript.isEmpty {
                    spokenTranscript = chunk
                } else {
                    spokenTranscript += " " + chunk
                }
            case .clearDictation:
                spokenTranscript = ""
                canvasDrawing = PKDrawing()
            case .submitExplainIt:
                submitAndEvaluate(announceWithVoice: true)
            case .saveMissedCards:
                saveSelectedCards()
            case .retryExplainIt:
                savedCardsBanner = false
                stage = .writing
            case .closeSession:
                dismiss()
            default:
                break
            }
        }
        .onDisappear {
            speechTranscriber.stopListening()
            recordSessionIfNeeded()
        }
        .onChange(of: speechTranscriber.transcript) { _, newText in
            if !newText.isEmpty {
                spokenTranscript = newText
            }
        }
        .onReceive(timer) { _ in
            if case .speaking = stage, isRecording {
                elapsedSeconds += 1
            }
        }
        .onReceive(waveTimer) { _ in
            if case .speaking = stage, isRecording {
                wavePhase += 0.35
            }
        }
    }

    // MARK: - Stage 1: Apple Pencil Writing Canvas

    private var writingStageView: some View {
        column { contentWidth in
            VStack(alignment: .leading, spacing: 14) {
                RevisoBackButton(label: "Back to practice") { dismiss() }
                    .padding(.top, 20)

                Text("Explain It Back")
                    .font(.appTitle(.bold))
                    .foregroundStyle(Color.appHeading)

                questionCard

                // PencilKit Canvas Card
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        HStack(spacing: 4) {
                            toolTogglePill(title: "Pen", active: !isEraser) { isEraser = false }
                            toolTogglePill(title: "Eraser", active: isEraser) { isEraser = true }
                        }
                        .padding(3)
                        .background(Capsule().fill(Color.appBackground))
                        .overlay(Capsule().stroke(Color.appBorder, lineWidth: 1))

                        Spacer()

                        HStack(spacing: 8) {
                            Button {
                                var strokes = canvasDrawing.strokes
                                if !strokes.isEmpty {
                                    strokes.removeLast()
                                    canvasDrawing = PKDrawing(strokes: strokes)
                                }
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.appLabel(.semibold))
                                    .foregroundStyle(Color.appBody)
                                    .frame(width: 36, height: 32)
                                    .surfaceCard(8)
                            }
                            .buttonStyle(.plain)

                            Button {
                                canvasDrawing = PKDrawing()
                            } label: {
                                Text("Clear")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.appBody)
                                    .padding(.horizontal, 12)
                                    .frame(height: 32)
                                    .surfaceCard(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)

                    Divider().overlay(Color.appBorder)

                    ZStack {
                        PencilCanvasRepresentable(drawing: $canvasDrawing, isEraser: isEraser)

                        if !hasDrawing {
                            VStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(Color.appPrimaryTint)
                                        .frame(width: 52, height: 52)
                                    Image(systemName: "pencil.line")
                                        .font(.system(size: 20))
                                        .foregroundStyle(Color.appPrimaryDeep)
                                }
                                Text("Start writing or sketching with your Apple Pencil")
                                    .font(.appBodyLarge(.semibold))
                                    .foregroundStyle(Color.appHeading)
                            }
                            .allowsHitTesting(false)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .surfaceCard(20)

                HStack {
                    Button { startSpeaking(skippedWriting: true) } label: {
                        Text("Skip Writing · Speak")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.appBody)
                            .padding(.horizontal, 20)
                            .frame(height: 46)
                            .surfaceCard(12)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if hasDrawing {
                        Button { startSpeaking(skippedWriting: false) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "mic")
                                Text("Done Writing · Speak Answer")
                            }
                            .font(.appBody(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 20)
            }
            .frame(width: contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Stage 2: Speak & Live Transcript

    private func speakingStageView(skippedWriting: Bool) -> some View {
        column { contentWidth in
            VStack(alignment: .leading, spacing: 16) {
                RevisoBackButton(label: "Back to writing") {
                    stage = .writing
                }
                .padding(.top, 20)

                Text("Explain It Back")
                    .font(.appTitle(.bold))
                    .foregroundStyle(Color.appHeading)

                questionCard

                HStack(alignment: .top, spacing: 20) {
                    if !skippedWriting && hasDrawing {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Your Apple Pencil Notes")
                                .font(.appBodyLarge(.bold))
                                .foregroundStyle(Color.appHeading)
                                .padding(18)
                            Divider().overlay(Color.appBorder)
                            PencilCanvasReadOnlyView(drawing: canvasDrawing)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .surfaceCard(20)
                    }

                    // Voice Recording & Live Transcript Card
                    VStack(spacing: 18) {
                        HStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.appDestructive)
                                    .frame(width: 8, height: 8)
                                Text(String(format: "REC · %02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60))
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color.appDestructive)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background(Capsule().fill(Color("RatingAgainTint")))
                            Spacer()
                        }

                        Spacer()

                        ZStack {
                            Circle()
                                .fill(Color.appPrimaryTint)
                                .frame(width: 84, height: 84)
                            Circle()
                                .fill(Color.appPrimaryDeep)
                                .frame(width: 54, height: 54)
                            Image(systemName: "mic.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(.white)
                        }

                        // Animated Waveform Bars
                        HStack(spacing: 4) {
                            ForEach(0..<26, id: \.self) { idx in
                                let amp = isRecording
                                    ? 10 + abs(sin(wavePhase + Double(idx) * 0.45)) * 28
                                    : 10.0
                                Capsule()
                                    .fill(Color.appPrimaryDeep)
                                    .frame(width: 3.5, height: amp)
                            }
                        }
                        .frame(height: 40)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("LIVE VOICE TRANSCRIPT")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.appPrimaryDeep)
                                Spacer()
                                Text(speechTranscriber.statusMessage)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.appSecondaryText)
                                    .lineLimit(1)
                            }

                            ZStack(alignment: .topLeading) {
                                if spokenTranscript.isEmpty {
                                    Text("Speak aloud using iPad microphone or type your explanation here…")
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Color.appSecondaryText)
                                        .padding(.top, 8)
                                        .padding(.leading, 4)
                                }
                                TextEditor(text: $spokenTranscript)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Color.appHeading)
                                    .scrollContentBackground(.hidden)
                                    .frame(height: 92)
                            }
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appBackground))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.appBorder, lineWidth: 1))

                        HStack(spacing: 12) {
                            Button {
                                isRecording.toggle()
                                if isRecording { speechTranscriber.startListening() } else { speechTranscriber.stopListening() }
                            } label: {
                                softLabel(isRecording ? "Pause Recording" : "Resume Recording")
                            }
                            .buttonStyle(.plain)

                            Button {
                                elapsedSeconds = 0
                                spokenTranscript = ""
                                speechTranscriber.reset()
                                isRecording = true
                                speechTranscriber.startListening()
                            } label: {
                                softLabel("Re-record")
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.appPrimaryDeep, lineWidth: 1.5))
                }

                HStack {
                    Spacer()
                    Button {
                        submitAndEvaluate()
                    } label: {
                        HStack(spacing: 8) {
                            if isEvaluating {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(isEvaluating ? "Evaluating with AI..." : "Submit & Check")
                        }
                        .font(.appBodyLarge(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 240, height: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appPrimaryDeep))
                    }
                    .buttonStyle(.plain)
                    .disabled(isEvaluating)
                    if skippedWriting { EmptyView() } else { Spacer() }
                }
                .padding(.bottom, 22)
            }
            .frame(width: contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Stage 3: Result & Key Idea Coverage (4:1647)

    private var resultStageView: some View {
        let coveredCount = outcomes.values.filter { $0 }.count
        let totalIdeas = max(stepCount, 1)

        return column { contentWidth in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    RevisoBackButton(label: "Back to practice") { dismiss() }
                        .padding(.top, 24)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your result")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                        Text(prompt.topicTitle)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color.appSecondaryText)
                    }

                    HStack(alignment: .top, spacing: 24) {
                        // Left Ring Card
                        VStack(spacing: 18) {
                            Spacer()
                            ZStack {
                                Circle()
                                    .stroke(Color.appPrimaryTint, lineWidth: 14)
                                    .frame(width: 164, height: 164)
                                Circle()
                                    .trim(from: 0, to: CGFloat(coveredCount) / CGFloat(totalIdeas))
                                    .stroke(Color.appPrimaryDeep, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 164, height: 164)

                                VStack(spacing: 4) {
                                    Text("\(coveredCount) of \(totalIdeas)")
                                        .font(.system(size: 34, weight: .bold))
                                        .foregroundStyle(Color.appHeading)
                                    Text("ideas covered so far")
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                            }

                            Spacer()

                            Button { if isLastStep { dismiss() } else { advanceToNextQuestion() } } label: {
                                capsuleLabel(isLastStep ? "Finish" : "Next question →", filled: true)
                            }
                            .buttonStyle(.plain)

                            Button { savedCardsBanner = false; stage = .writing } label: {
                                capsuleLabel("Try this question again", filled: false)
                            }
                            .buttonStyle(.plain)

                            Button { dismiss() } label: {
                                capsuleLabel(isLastStep ? "Back to topic" : "Stop here", filled: false)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(24)
                        .frame(width: min(340, contentWidth * 0.34))
                        .frame(minHeight: 460, alignment: .top)
                        .surfaceCard(22)

                        // Right Coverage Checklist + Save Selected Cards
                        VStack(spacing: 20) {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    Text("What your answer covered")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(Color.appHeading)
                                    Spacer()
                                    if usedAppleIntelligence {
                                        Label("Apple Intelligence", systemImage: "apple.intelligence")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(Color.appPrimaryDeep)
                                            .padding(.horizontal, 10)
                                            .frame(height: 26)
                                            .background(Capsule().fill(Color.appPrimaryTint))
                                    }
                                }

                                if !evaluationFeedback.isEmpty {
                                    Text(evaluationFeedback)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Color.appBody)
                                        .padding(12)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appBackground))
                                }

                                ForEach(Array(prompt.keyIdeas.enumerated()), id: \.element.id) { idx, idea in
                                    let isCovered = coverageResults[safe: idx] ?? false
                                    HStack(spacing: 12) {
                                        Image(systemName: isCovered ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .font(.system(size: 18))
                                            .foregroundStyle(isCovered ? Color("RatingEasy") : Color("RatingHard"))

                                        Text(idea.title)
                                            .font(.system(size: 14.5, weight: .semibold))
                                            .foregroundStyle(Color.appHeading)

                                        Spacer()

                                        Text(isCovered ? "Included" : "Not included")
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(isCovered ? Color.appSecondaryText : Color("RatingHard"))
                                    }
                                    if idx < prompt.keyIdeas.count - 1 {
                                        Divider().overlay(Color.appBorder)
                                    }
                                }
                            }
                            .padding(22)
                            .surfaceCard(20)

                            // Missed concept cards builder
                            VStack(alignment: .leading, spacing: 14) {
                                Text(prompt.sampleSummary)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Color.appBody)

                                HStack(spacing: 14) {
                                    ForEach(prompt.suggestedCards) { tpl in
                                        let isChecked = selectedCardIDs.contains(tpl.id)
                                        Button {
                                            if isChecked {
                                                selectedCardIDs.remove(tpl.id)
                                            } else {
                                                selectedCardIDs.insert(tpl.id)
                                            }
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                                    .font(.system(size: 18))
                                                    .foregroundStyle(Color.appPrimaryDeep)
                                                Text(tpl.label)
                                                    .font(.appBody(.semibold))
                                                    .foregroundStyle(Color.appHeading)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 14)
                                            .frame(height: 46)
                                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryTint))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                HStack(spacing: 14) {
                                    Button(action: saveSelectedCards) {
                                        HStack(spacing: 8) {
                                            Image(systemName: "square.on.square")
                                            Text(savedCardsBanner ? "Saved to Flashcards!" : "Save selected cards")
                                        }
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 20)
                                        .frame(height: 44)
                                        .background(Capsule().fill(savedCardsBanner ? Color("RatingEasy") : Color.appPrimaryDeep))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(selectedCardIDs.isEmpty || savedCardsBanner)
                                }
                            }
                            .padding(22)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.appPrimaryTint.opacity(0.45)))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.appBorder, lineWidth: 1))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.bottom, 32)
                }
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var questionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("QUESTION \(min(step + 1, stepCount)) OF \(stepCount)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.appPrimaryDeep)
            Text(prompt.question)
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(Color.appHeading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(16)
    }

    private func toolTogglePill(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(active ? .white : Color.appBody)
                .frame(width: 72, height: 28)
                .background(Capsule().fill(active ? Color.appPrimaryDeep : Color.clear))
        }
        .buttonStyle(.plain)
    }

    /// Full-width column with the standard side margins; hands the usable width to its content.
    private func column<Content: View>(@ViewBuilder _ content: @escaping (CGFloat) -> Content) -> some View {
        GeometryReader { proxy in
            let pad = AppSpacing.screenMargin(isCompact: proxy.size.width < 820)
            content(max(300, proxy.size.width - pad * 2))
        }
    }

    private func capsuleLabel(_ title: String, filled: Bool) -> some View {
        Text(title)
            .font(.system(size: 14.5, weight: .bold))
            .foregroundStyle(filled ? Color.white : Color.appHeading)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Capsule().fill(filled ? Color.appPrimaryDeep : Color.appSurface))
            .overlay(Capsule().stroke(Color.appBorder, lineWidth: filled ? 0 : 1))
    }

    private func softLabel(_ title: String) -> some View {
        Text(title)
            .font(.appLabel(.semibold))
            .foregroundStyle(Color.appHeading)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appBackground))
    }

    private func startSpeaking(skippedWriting: Bool, resetTimer: Bool = true) {
        if resetTimer { elapsedSeconds = 0 }
        isRecording = true
        speechTranscriber.startListening()
        stage = .speaking(skippedWriting: skippedWriting)
    }

    private func saveSelectedCards() {
        for tpl in prompt.suggestedCards where selectedCardIDs.contains(tpl.id) {
            store.addCustomFlashcard(chapterID: chapter.id, topicTitle: prompt.topicTitle,
                                     question: tpl.question, answer: tpl.answer, keyPoints: tpl.keyPoints)
        }
        savedCardsBanner = true
    }

    private var stageIndex: Int {
        switch stage {
        case .writing: return 0
        case .speaking: return 1
        case .result: return 2
        }
    }

    private func syncVoiceContext() {
        voice.screenContext = .explainIt(chapterTitle: chapter.title, stageIndex: stageIndex)
    }

    private func submitAndEvaluate(announceWithVoice: Bool = false) {
        isRecording = false
        speechTranscriber.stopListening()
        isEvaluating = true
        let drawing = canvasDrawing
        let spoken = spokenTranscript
        let activePrompt = prompt

        Task {
            // Handwriting is read with on-device OCR so written answers are checked, not just credited.
            var combined = spoken
            if !drawing.strokes.isEmpty {
                let bounds = drawing.bounds.insetBy(dx: -24, dy: -24)
                let ink = drawing.image(from: bounds, scale: 2)
                let page = UIGraphicsImageRenderer(size: ink.size).image { context in
                    UIColor.white.setFill()
                    context.fill(CGRect(origin: .zero, size: ink.size))
                    ink.draw(at: .zero)
                }
                let written = await OCRTextRecognizer.recognize(in: page).text
                combined = [spoken, written].filter { !$0.isEmpty }.joined(separator: " ")
            }
            let evaluation = await AppleIntelligenceService.evaluateExplainItBack(
                prompt: activePrompt,
                chapter: chapter,
                transcript: combined,
                hasPencilNotes: !drawing.strokes.isEmpty
            )
            await MainActor.run {
                coverageResults = evaluation.coverage
                evaluationFeedback = evaluation.feedback
                usedAppleIntelligence = evaluation.usedAppleIntelligence
                isEvaluating = false
                outcomes[step] = evaluation.coverage.first ?? false
                if !drawing.strokes.isEmpty { usedPencil = true }
                stage = .result
                if announceWithVoice {
                    voice.speak(evaluation.feedback)
                }
            }
        }
    }

    private func advanceToNextQuestion() {
        totalSeconds += elapsedSeconds
        step = min(step + 1, stepCount - 1)
        canvasDrawing = PKDrawing()
        spokenTranscript = ""
        speechTranscriber.reset()
        coverageResults = []
        evaluationFeedback = ""
        elapsedSeconds = 0
        savedCardsBanner = false
        isRecording = false
        selectedCardIDs = Set(prompt.suggestedCards.map(\.id))
        stage = .writing
        voice.speak("Question \(step + 1) of \(stepCount). \(prompt.question)")
    }

    /// One practice record per session, covering every question that was answered.
    private func recordSessionIfNeeded() {
        guard !sessionRecorded, !outcomes.isEmpty else { return }
        sessionRecorded = true
        let covered = outcomes.values.filter { $0 }.count
        let pct = Int((Double(covered) / Double(max(outcomes.count, 1)) * 100).rounded())
        let seconds = totalSeconds + elapsedSeconds
        let subject = SubjectItem(id: subjectID, name: subjectName, subtitleSummary: "", iconAssetName: "SubjectBookIcon")
        store.recordPracticeCompletion(
            subject: subject,
            chapter: chapter,
            topicTitles: [fullPrompt.topicTitle],
            modeLabel: "Explain It Back",
            recallScore: pct,
            minutesSpent: max(3, Int(ceil(Double(max(seconds, 60)) / 60.0)) + (usedPencil ? 2 : 0))
        )
    }
}

// MARK: - PencilKit Wrappers

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
