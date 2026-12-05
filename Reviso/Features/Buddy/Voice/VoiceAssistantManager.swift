import AVFoundation
import Foundation
import Observation
import Speech

// MARK: - Active Screen Context, Conversation & Dispatched Actions

enum VoiceScreenContext: Equatable {
    case home
    case library
    case bookDetail(bookTitle: String, chapterTitles: [String])
    case chapterWorkspace(chapterTitle: String, tab: ChapterWorkspaceTab)
    case practiceSetup
    case flashcards(chapterTitle: String, isFlipped: Bool, sessionComplete: Bool)
    case quiz(chapterTitle: String, optionCount: Int, hasChecked: Bool, sessionComplete: Bool)
    case explainIt(chapterTitle: String, stageIndex: Int)
    case mindMap(chapterTitle: String, isReviewing: Bool, hasFocusedBranch: Bool)
    case profile
}

enum VoiceDispatchedAction: Equatable {
    // Flashcards
    case readCard
    case flipCard(toBack: Bool?)
    case evaluateFlashcardSpokenAnswer(String)
    case rateCard(ReviewRating)
    case bookmarkCard
    case restartFlashcards
    case closeSession

    // Quiz
    case readQuestion
    case selectQuizOption(Int)
    case matchQuizAnswerByText(String)
    case checkQuizAnswer
    case nextQuizQuestion
    case reviewWrongQuizQuestions
    case askAnotherQuizQuestion
    case explainWrongQuizAnswer
    case makeQuizHarder
    case switchQuizToOralMode

    // Explain It Back / Written Practice
    case startWriting
    case startSpeaking
    case dictateText(String)
    case clearDictation
    case submitExplainIt
    case retryExplainIt
    case saveMissedCards

    // Mind Map
    case buildMindMapFromReview
    case readMindMapOverview
    case focusMindMapBranch(index: Int?, query: String?)
    case nextMindMapBranch
    case collapseMindMapBranch
    case addMindMapNode(String)
    case saveMindMap

    // Library / Topic Revision / Notes
    case selectWorkspaceTab(ChapterWorkspaceTab)
    case focusTopicContent(title: String, summary: String)
    case readNotesSummary
    case generateFlashcardsQuick
    case markTopicCompleted
}

struct VoiceCommandEnvelope: Identifiable, Equatable {
    let id = UUID()
    let action: VoiceDispatchedAction
}

struct StudyBuddyChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isStudent: Bool
    let text: String
    let executedActions: [String]
    var methodChoicesTopic: String? = nil
    var methodChoicesSubject: String? = nil
    var followUpSuggestions: [String] = []
    let timestamp: Date = Date()
}

enum StudyMethodChoice: String, CaseIterable, Identifiable {
    case flashcards = "Flashcards"
    case quiz = "Quiz"
    case explainIt = "Explain It Back"
    case summarize = "Summarize"
    case aiChat = "Deep Chat"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .flashcards: return "Narrate & auto-rate recall"
        case .quiz: return "Spoken Q&A practice"
        case .explainIt: return "Teach it back + Pencil"
        case .summarize: return "Key points from notes"
        case .aiChat: return "Ask anything, go deeper"
        }
    }

    var iconName: String {
        switch self {
        case .flashcards: return "rectangle.stack.fill"
        case .quiz: return "questionmark.circle.fill"
        case .explainIt: return "mic.and.signal.meter.fill"
        case .summarize: return "doc.text.magnifyingglass"
        case .aiChat: return "sparkles"
        }
    }
}

enum StudyBuddyQuickAction: String, CaseIterable, Identifiable {
    case flashcards = "Flashcards"
    case oralQuiz = "Oral Quiz"
    case explainIt = "Explain It Back"
    case dueReviews = "Due Schedule"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .flashcards: return "rectangle.stack.fill"
        case .oralQuiz: return "questionmark.circle.fill"
        case .explainIt: return "mic.fill"
        case .dueReviews: return "calendar.badge.clock"
        }
    }

    var sampleUtterance: String {
        switch self {
        case .flashcards: return "Flashcards for this chapter"
        case .oralQuiz: return "Oral quiz on this chapter"
        case .explainIt: return "Explain it back on this chapter"
        case .dueReviews: return "What cards are due for revision?"
        }
    }
}

// MARK: - Centralized VoiceService + AssistantService + AppActionController

@Observable
@MainActor
final class VoiceAssistantManager: NSObject, AVSpeechSynthesizerDelegate {
    // Panel & Audio States
    var isHUDExpanded: Bool = false {
        didSet {
            // Closing the panel hands the microphone back to the "Hey Buddy" standby.
            if oldValue && !isHUDExpanded {
                if isListening && !isStandbyWakeListening { stopListening() }
                restartStandbyAfterDelay()
            }
        }
    }
    var isListening: Bool = false
    var isProcessing: Bool = false
    var isPaused: Bool = false
    var isContinuousMode: Bool = false
    /// "Hey Buddy" works like Siri: it wakes Buddy for one request, then Buddy goes back to waiting. On by default; the
    /// student can switch it off in the voice menu.
    var isWakeWordEnabled: Bool = true {
        didSet { UserDefaults.standard.set(isWakeWordEnabled, forKey: "reviso.v5.wakeWord") }
    }
    var wakeWordNotice: String? = nil
    var isStandbyWakeListening: Bool = false
    var isSpeaking: Bool = false
    var voiceFeedbackEnabled: Bool = true
    var selectedVoiceIdentifier: String? = nil
    var voiceGuidedSession: Bool = false
    var micUnavailableNotice: String? = nil

    // Transcript, History & Visual Confirmation
    var liveTranscript: String = ""
    var lastExecutedMessage: String = ""
    var lastErrorMessage: String? = nil
    var lastSpokenResponse: String = ""
    var conversationHistory: [StudyBuddyChatMessage] = []

    // Student Context & Active Practice Dispatch
    var screenContext: VoiceScreenContext = .home {
        didSet {
            // "Hey Buddy" is a Home feature: standby follows the student onto Home and stops when they leave.
            if screenContext == .home && oldValue != .home {
                // Back on Home: no practice session owns the microphone any more, so it closes until "Hey Buddy" or a tap.
                isContinuousMode = false
                if isListening && !isStandbyWakeListening { stopListening() }
                restartStandbyAfterDelay()
            }
            else if screenContext != .home && isStandbyWakeListening { suspendStandby() }
        }
    }
    var latestCommand: VoiceCommandEnvelope? = nil
    var lastWrongQuestionExplanation: String? = nil
    var pendingDestructiveAction: String? = nil
    var isDeepChatActive: Bool = false { didSet { if !isDeepChatActive { deepChat = nil } } }
    var activeDiscussionTopic: String? = nil
    var activeDiscussionSubject: String? = nil
    var activeDiscussionChapter: ChapterItem? = nil
    /// The running deep-chat conversation (memory of what was asked and which parts of the notes were used).
    private var deepChat: DeepChatSession?

    private struct IntentStepOutcome {
        var actionBadge: String?
        var spokenReply: String?
        var triggersOralAutoRead: Bool = false
        var methodChoicesTopic: String? = nil
        var methodChoicesSubject: String? = nil
        var followUpSuggestions: [String] = []
    }

    // Speech Engines
    private let synthesizer = AVSpeechSynthesizer()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var debounceTask: Task<Void, Never>?
    private var standbyRefreshTask: Task<Void, Never>?
    private var thinkingTask: Task<Void, Never>?
    /// Later parts of a long reply, spoken when the student says "continue".
    private var speechContinuation: [String] = []
    private var idleRestarts = 0
    private var collapseTask: Task<Void, Never>?
    private var listenWindowTask: Task<Void, Never>?
    /// The last thing Buddy said, shown briefly as a banner when a command takes the student away from Home.
    var replyToast: String?
    var replyToastNonce = UUID()
    private var lastDispatchedRawTranscript: String = ""
    private var shouldResumeListeningAfterSpeech = false
    private var activeUtterances = Set<ObjectIdentifier>()

    private weak var store: AppStore?

    override init() {
        super.init()
        synthesizer.delegate = self
        isWakeWordEnabled = UserDefaults.standard.object(forKey: "reviso.v5.wakeWord") as? Bool ?? true
        seedWelcomeIfNeeded()
    }

    func attach(store: AppStore) {
        self.store = store
    }

    var contextSnapshot: StudentContextSnapshot {
        let subjectName = store?.activeSubjects.first(where: { $0.id == store?.voiceTargetSubjectID })?.name
        return StudentContextSnapshot(
            screenContext: screenContext,
            selectedSubjectName: subjectName ?? activeDiscussionSubject,
            selectedChapterTitle: store?.voiceTargetChapter?.title ?? activeDiscussionChapter?.title,
            selectedTopicTitle: store?.voiceSelectedTopicTitle ?? activeDiscussionTopic,
            dueReviewsCount: store?.dueFlashcardCount(on: Date()) ?? 0,
            lastWrongExplanation: lastWrongQuestionExplanation,
            isDeepChatActive: isDeepChatActive,
            activeDiscussionTopic: activeDiscussionTopic
        )
    }

    private func seedWelcomeIfNeeded() {
        guard conversationHistory.isEmpty else { return }
        conversationHistory.append(
            StudyBuddyChatMessage(
                isStudent: false,
                text: "Say \"Buddy\" or tap the mic, then say \"I want to study flashcards for [chapter]\" or \"Quiz me on [chapter]\". I'll read each question aloud, listen to your answer, and mark Easy, Medium, or Hard automatically.",
                executedActions: [],
                followUpSuggestions: ["Flashcards for Life Processes", "Quiz me on Life Processes"]
            )
        )
    }

    func chooseStudyMethod(_ method: StudyMethodChoice, topic: String) {
        let target = topic.isEmpty ? (activeDiscussionTopic ?? activeDiscussionChapter?.title ?? "Uploaded material") : topic
        switch method {
        case .flashcards:
            submitSpokenOrTypedCommand("Flashcards for \(target)")
        case .quiz:
            submitSpokenOrTypedCommand("Quiz me on \(target)")
        case .explainIt:
            submitSpokenOrTypedCommand("Explain it back on \(target)")
        case .summarize:
            submitSpokenOrTypedCommand("Summarize these notes")
        case .aiChat:
            submitSpokenOrTypedCommand("AI deep chat about \(target)")
        }
    }

    // MARK: - Microphone Controls (Start / Stop / Pause / Resume / Replay)

    func togglePanel() {
        isHUDExpanded.toggle()
        if !isHUDExpanded && isWakeWordEnabled && !isListening && !isSpeaking {
            startWakeWordStandby()
        }
    }

    func toggleWakeWordMode() {
        isWakeWordEnabled.toggle()
        if isWakeWordEnabled {
            restartStandbyAfterDelay()
        } else {
            suspendStandby()
        }
    }

    /// Standby listens only while the app is open and Buddy is idle. Stops it (e.g. when the app leaves the foreground).
    func suspendStandby() {
        standbyRefreshTask?.cancel()
        guard isStandbyWakeListening else { return }
        isStandbyWakeListening = false
        teardownAudioEngine()
        isListening = false
        liveTranscript = ""
    }

    /// Like Siri's card, the panel opened by "Hey Buddy" goes away a little after the answer if nothing else happens.
    private func scheduleAutoCollapse() {
        collapseTask?.cancel()
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(14))
            guard let self, !Task.isCancelled, self.isWakeWordEnabled, !self.isContinuousMode, !self.isListening,
                  !self.isSpeaking, !self.isProcessing, self.screenContext == .home else { return }
            self.isHUDExpanded = false
        }
    }

    func restartStandbyAfterDelay() {
        standbyRefreshTask?.cancel()
        standbyRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled else { return }
            self.startWakeWordStandby()
        }
    }

    func startWakeWordStandby() {
        guard isWakeWordEnabled, screenContext == .home, !isContinuousMode, !isSpeaking, !isProcessing, !(isListening && !isStandbyWakeListening) else { return }
        // Always-on listening must stay on the device: without on-device recognition it would stream audio to a server.
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            wakeWordNotice = "\"Hey Buddy\" needs on-device speech recognition, which isn't available here. Tap the mic instead."
            return
        }
        wakeWordNotice = nil
        isStandbyWakeListening = true
        isPaused = false
        teardownAudioEngine()
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                guard status == .authorized else { self.isStandbyWakeListening = false; return }
                await self.beginAudioRecognition()
            }
        }
    }

    func toggleMicrophone() {
        if isListening && !isStandbyWakeListening {
            stopListening()
        } else {
            isStandbyWakeListening = false
            isHUDExpanded = true
            startListening()
        }
    }

    func startListening() {
        lastErrorMessage = nil
        micUnavailableNotice = nil
        isPaused = false
        stopSpeaking(resumeAfter: false)
        teardownAudioEngine()

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                guard status == .authorized else {
                    self.isListening = false
                    self.isHUDExpanded = true
                    self.micUnavailableNotice = "Speech recognition permission unavailable — type commands below to operate Reviso."
                    return
                }
                await self.beginAudioRecognition()
            }
        }
    }

    func pauseListening() {
        debounceTask?.cancel()
        teardownAudioEngine()
        isListening = false
        isPaused = true
        lastExecutedMessage = "Voice paused"
    }

    func resumeListening() {
        isPaused = false
        isHUDExpanded = true
        startListening()
    }

    func stopListening() {
        debounceTask?.cancel()
        shouldResumeListeningAfterSpeech = false
        isStandbyWakeListening = false
        teardownAudioEngine()
        isListening = false
        isPaused = false
        stopSpeaking(resumeAfter: false)
    }

    func replayLastResponse() {
        let text = lastSpokenResponse.isEmpty
            ? (conversationHistory.last(where: { !$0.isStudent })?.text ?? "")
            : lastSpokenResponse
        guard !text.isEmpty else { return }
        speak(text, resumeAfter: false)
    }

    func toggleContinuousMode() {
        isContinuousMode.toggle()
        if isContinuousMode {
            speak("Continuous hands-free mode enabled.", resumeAfter: true)
            if !isListening {
                startListening()
            }
        } else {
            speak("Single command mode.", resumeAfter: false)
        }
    }

    func runQuickAction(_ action: StudyBuddyQuickAction) {
        submitSpokenOrTypedCommand(action.sampleUtterance)
    }

    // MARK: - Text-to-Speech (Humanized Neural Voice + Smooth Single-Utterance Pacing)

    var availableHumanVoices: [AVSpeechSynthesisVoice] {
        let robotKeywords = [
            "eloquence", "albert", "eddy", "flo", "fred", "grandma", "grandpa",
            "jester", "junior", "kathy", "ralph", "reed", "rocko", "sandy",
            "shelley", "trinoids", "zarvox", "wobble", "bad news", "good news",
            "bahh", "bells", "boing", "bubbles", "cellos", "organ", "superstar", "whisper"
        ]
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                let langOK = voice.language.hasPrefix("en-US") || voice.language.hasPrefix("en-IN") || voice.language.hasPrefix("en-GB") || voice.language.hasPrefix("en-AU")
                let nameLower = voice.name.lowercased()
                let idLower = voice.identifier.lowercased()
                let isNoveltyOrRobot = robotKeywords.contains { nameLower.contains($0) || idLower.contains($0) }
                return langOK && !isNoveltyOrRobot
            }
            .sorted { a, b in
                if a.quality != b.quality {
                    return a.quality.rawValue > b.quality.rawValue
                }
                return a.name < b.name
            }
    }

    private var voiceCandidates: [VoiceCandidate] {
        AVSpeechSynthesisVoice.speechVoices().map {
            VoiceCandidate(identifier: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }
    }

    var preferredNaturalVoice: AVSpeechSynthesisVoice? {
        let region = Locale.current.region?.identifier
        if let best = VoiceRanking.best(voiceCandidates, region: region, userChoice: selectedVoiceIdentifier),
           let voice = AVSpeechSynthesisVoice(identifier: best.identifier) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// Non-nil when only compact voices are installed.
    var voiceUpgradeHint: String? {
        VoiceRanking.suggestsBetterVoice(voiceCandidates, region: Locale.current.region?.identifier) ? VoiceRanking.downloadHint : nil
    }

    private func formatForNaturalSpeech(_ text: String) -> String {
        var clean = text
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "6CO₂ + 12H₂O", with: "six molecules of carbon dioxide and twelve of water")
            .replacingOccurrences(of: "CO₂", with: "carbon dioxide")
            .replacingOccurrences(of: "H₂O", with: "water")
            .replacingOccurrences(of: "C₆H₁₂O₆", with: "glucose")
            .replacingOccurrences(of: "O₂", with: "oxygen")
            .replacingOccurrences(of: "—[", with: ", using ")
            .replacingOccurrences(of: "]→", with: ", produces ")
            .replacingOccurrences(of: "→", with: ", produces ")
            .replacingOccurrences(of: "·", with: ", ")
            .replacingOccurrences(of: "›", with: ", ")
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "\n\n", with: ". ")
            .replacingOccurrences(of: "\n", with: ", ")
        while clean.contains("  ") {
            clean = clean.replacingOccurrences(of: "  ", with: " ")
        }
        return clean.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func speak(_ text: String, resumeAfter: Bool? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lastSpokenResponse = trimmed
        guard voiceFeedbackEnabled else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let resumeFlag = resumeAfter ?? isContinuousMode
        if isListening {
            teardownAudioEngine()
            isListening = false
            shouldResumeListeningAfterSpeech = resumeFlag
        } else {
            shouldResumeListeningAfterSpeech = resumeFlag
        }

        let chunks = SpeechPlanner.plan(formatForNaturalSpeech(trimmed))
        guard !chunks.isEmpty else { return }
        let voice = preferredNaturalVoice
        let baseRate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        activeUtterances = []
        let utterances = chunks.map { chunk -> AVSpeechUtterance in
            let utterance = AVSpeechUtterance(string: chunk.text)
            utterance.voice = voice
            utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, baseRate * chunk.rate))
            utterance.pitchMultiplier = chunk.pitch
            utterance.volume = 1.0
            utterance.preUtteranceDelay = 0
            utterance.postUtteranceDelay = chunk.pauseAfter
            activeUtterances.insert(ObjectIdentifier(utterance))
            return utterance
        }
        isSpeaking = true
        utterances.forEach { synthesizer.speak($0) }
    }

    /// Speaks one short part of a reply and says how to hear the rest.
    private func speakNextPart(first: String? = nil) {
        let part = first ?? (speechContinuation.isEmpty ? nil : speechContinuation.removeFirst())
        guard let part else { return }
        speak(speechContinuation.isEmpty ? part : part + " Say continue for more.")
    }

    func stopSpeaking(resumeAfter: Bool = false) {
        shouldResumeListeningAfterSpeech = resumeAfter
        activeUtterances = []
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    /// Callbacks for utterances that were already cancelled arrive late; only utterances still in the active set count,
    /// otherwise a cancelled reply could flip `isSpeaking` off while the next one is playing and the mic would open on Buddy's own voice.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtterances.remove(id) != nil else { return }
            if self.activeUtterances.isEmpty {
                self.isSpeaking = false
                if self.shouldResumeListeningAfterSpeech && !self.isPaused {
                    self.shouldResumeListeningAfterSpeech = false
                    self.startListening()
                } else if self.isWakeWordEnabled && !self.isListening && !self.isContinuousMode {
                    self.restartStandbyAfterDelay()
                    self.scheduleAutoCollapse()
                }
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.activeUtterances.remove(id) != nil else { return }
            if self.activeUtterances.isEmpty { self.isSpeaking = false }
        }
    }

    // MARK: - Utterance Processing & Sequential Intent Execution

    func submitSpokenOrTypedCommand(_ rawText: String) {
        let stripped = stripWakeWordPrefix(rawText)
        let clean = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        isStandbyWakeListening = false
        isHUDExpanded = true
        // "Continue" hears the next part of a long answer.
        let normalized = clean.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        if !speechContinuation.isEmpty, SpokenReply.continuePhrases.contains(normalized) {
            liveTranscript = clean
            conversationHistory.append(StudyBuddyChatMessage(isStudent: true, text: clean, executedActions: []))
            speakNextPart()
            return
        }
        speechContinuation = []
        liveTranscript = clean
        debounceTask?.cancel()

        // A new recognition session per command: transcripts must not accumulate, or an old command is heard again with the next one.
        if isListening {
            teardownAudioEngine()
            isListening = false
            if isContinuousMode { shouldResumeListeningAfterSpeech = true }
        }
        idleRestarts = 0
        collapseTask?.cancel()

        let intents = IntentRouter.parseSequential(
            clean,
            context: contextSnapshot,
            hasPendingConfirmation: pendingDestructiveAction != nil
        )

        conversationHistory.append(
            StudyBuddyChatMessage(isStudent: true, text: clean, executedActions: [])
        )

        Task {
            await executeSequentialIntents(intents, originalUtterance: clean)
        }
    }

    private func executeSequentialIntents(_ intents: [StudyBuddyIntent], originalUtterance: String) async {
        guard let store else { return }
        isProcessing = true
        lastErrorMessage = nil
        // A slow answer (the language model can take several seconds) must not look like silence.
        thinkingTask?.cancel()
        thinkingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(2500))
            guard let self, !Task.isCancelled, self.isProcessing, !self.isSpeaking else { return }
            self.speak("One moment.", resumeAfter: false)
        }

        var actionBadges: [String] = []
        var spokenReplies: [String] = []
        var suppressFinalReplayAfterOralLaunch = false
        var methodTopic: String? = nil
        var methodSubject: String? = nil
        var suggestions: [String] = []

        for (stepIdx, intent) in intents.enumerated() {
            let outcome = await executeSingleIntent(intent, store: store)
            if let badge = outcome.actionBadge {
                actionBadges.append(badge)
            }
            if let reply = outcome.spokenReply, !reply.isEmpty {
                spokenReplies.append(reply)
            }
            if outcome.triggersOralAutoRead {
                suppressFinalReplayAfterOralLaunch = true
            }
            if let topic = outcome.methodChoicesTopic {
                methodTopic = topic
                methodSubject = outcome.methodChoicesSubject
            }
            if !outcome.followUpSuggestions.isEmpty {
                suggestions = outcome.followUpSuggestions
            }
            // Brief settle pause between multi-step NavigationStack transitions
            if intents.count > 1 && stepIdx < intents.count - 1 {
                try? await Task.sleep(for: .milliseconds(220))
            }
        }

        thinkingTask?.cancel()
        isProcessing = false
        let finalReply = spokenReplies.isEmpty
            ? "Done."
            : spokenReplies.joined(separator: " ")

        lastExecutedMessage = actionBadges.last ?? finalReply
        conversationHistory.append(
            StudyBuddyChatMessage(
                isStudent: false,
                text: finalReply,
                executedActions: actionBadges,
                methodChoicesTopic: methodTopic,
                methodChoicesSubject: methodSubject,
                followUpSuggestions: suggestions
            )
        )

        // When Oral Quiz launches, QuizPracticeView reads Question 1 directly after a short beat so TTS doesn't collide
        replyToast = finalReply
        replyToastNonce = UUID()
        if !suppressFinalReplayAfterOralLaunch {
            speechContinuation = Array(SpokenReply.parts(finalReply).dropFirst())
            speakNextPart(first: SpokenReply.parts(finalReply).first ?? finalReply)
            // Muted Buddy: nothing will finish speaking. In a practice session listen for the next answer; otherwise go back to waiting.
            if !isSpeaking {
                if isContinuousMode && !isListening && !isPaused { startListening() }
                else if !isContinuousMode { restartStandbyAfterDelay(); scheduleAutoCollapse() }
            }
        } else {
            lastSpokenResponse = finalReply
        }
    }

    private func executeSingleIntent(
        _ intent: StudyBuddyIntent,
        store: AppStore
    ) async -> IntentStepOutcome {
        func reply(_ badge: String? = nil, _ text: String?, oralAutoRead: Bool = false, methodTopic: String? = nil, methodSubject: String? = nil, followUps: [String] = []) -> IntentStepOutcome {
            IntentStepOutcome(
                actionBadge: badge,
                spokenReply: text,
                triggersOralAutoRead: oralAutoRead,
                methodChoicesTopic: methodTopic,
                methodChoicesSubject: methodSubject,
                followUpSuggestions: followUps
            )
        }

        let sourceTopicSuggestions = Array(DocumentTopicExtractor.uniqueTopics(store.savedNotes.filter {
            UploadedStudyContent.isReadable($0.extractedText)
        }.flatMap(\.detectedTopics)).prefix(3))

        // "Summarize this" or a follow-up with nothing open: use the chapter the student imported most recently, never a chapter without notes.
        switch intent {
        case .summarizeCurrentNotes, .askFollowUpQuestion, .explainTopic(_, true):
            if activeDiscussionChapter == nil, store.voiceTargetChapter == nil,
               let focus = LearningService.resolveSubjectAndChapter(matching: nil, in: store) {
                activeDiscussionChapter = focus.chapter
                activeDiscussionSubject = focus.subject.name
                activeDiscussionTopic = activeDiscussionTopic ?? focus.chapter.title
            }
        default: break
        }

        let requiredChapter: ChapterItem?
        let needsMaterial: Bool
        switch intent {
        case .startQuiz(let topic, _, _, _), .startFlashcards(let topic, _), .startFeynman(let topic), .startAIChatOnTopic(let topic):
            requiredChapter = LearningService.resolveSubjectAndChapter(matching: topic ?? activeDiscussionTopic, in: store)?.chapter
            needsMaterial = true
        case .generateMindMap(let topic, let useCurrent):
            requiredChapter = LearningService.resolveSubjectAndChapter(matching: useCurrent ? activeDiscussionTopic : topic, in: store)?.chapter
            needsMaterial = true
        case .explainTopic(let query, let useCurrent):
            requiredChapter = useCurrent ? (activeDiscussionChapter ?? store.voiceTargetChapter) : LearningService.resolveSubjectAndChapter(matching: query, in: store)?.chapter
            needsMaterial = true
        case .summarizeCurrentNotes, .askFollowUpQuestion:
            requiredChapter = activeDiscussionChapter ?? store.voiceTargetChapter
            needsMaterial = true
        default:
            requiredChapter = nil
            needsMaterial = false
        }
        if needsMaterial, requiredChapter.map({ store.hasImportedMaterial(forChapter: $0.id) }) != true {
            let available = LearningService.chaptersWithMaterial(in: store).map(\.chapter.title)
            if requiredChapter == nil, !available.isEmpty {
                let list = available.prefix(4).joined(separator: ", ")
                return reply("Not in your notes", "I couldn't find that in your notes. You have notes for \(list). Say one of those, or add notes for it in Library.",
                             followUps: available.prefix(3).map { "Flashcards for \($0)" })
            }
            return reply("Import material first", UploadedStudyContent.importMessage)
        }

        switch intent {
        // Meta Controls
        case .pauseListening:
            pauseListening()
            return reply("Voice Paused", "Paused listening. Tap Resume whenever you're ready.")
        case .resumeListening:
            resumeListening()
            return reply("Listening Resumed", "Listening again.")
        case .stopListening:
            stopListening()
            return reply("Stopped Mic", "Stopped listening.")
        case .stopSpeaking:
            stopSpeaking(resumeAfter: isContinuousMode)
            return reply("Speech Stopped", nil)
        case .replayLastResponse:
            replayLastResponse()
            return reply("Replayed Response", nil)
        case .enableContinuousMode:
            isContinuousMode = true
            return reply("Hands-Free On", "Continuous listening mode is active.")
        case .confirmPendingAction:
            let pending = pendingDestructiveAction
            pendingDestructiveAction = nil
            return reply("Confirmed", "Confirmed \(pending ?? "action").")
        case .cancelPendingAction:
            pendingDestructiveAction = nil
            return reply("Cancelled", "Okay, cancelled that request.")
        case .requestConfirmationRequired(let description):
            pendingDestructiveAction = description
            return reply(nil, "Just to be safe — are you sure you want to \(description)? Say Yes to confirm or Cancel.")

        // Navigation
        case .openHome:
            store.triggerVoiceHome()
            return reply("Opened Home", "Opened Home.")
        case .openLibrary:
            store.openLibraryRoot()
            return reply("Opened Library", "Opened your Library. Tell me any subject or topic you'd like to explore!", followUps: sourceTopicSuggestions)
        case .openPractice:
            store.selectedTab = .practice
            return reply("Opened Practice", "Opened Practice Hub.")
        case .openProfile:
            store.triggerVoiceOpenProfile()
            return reply("Opened Profile", "Opened your Profile & Progress.")
        case .goBack:
            switch screenContext {
            case .flashcards, .quiz, .explainIt, .mindMap:
                dispatch(.closeSession)
                return reply("Returned", "Returned from practice.")
            default:
                store.triggerVoiceBackNavigation()
                return reply("Went Back", "Went back.")
            }
        case .openSubject(let subjectName):
            if let subj = LearningService.ensureSubjectByName(subjectName, in: store) {
                store.openVoiceSubject(subj)
                activeDiscussionSubject = subj.name
                let sampleChapters = store.books(for: subj).flatMap(\.chapters).prefix(3).map(\.title)
                return reply("Opened \(subj.name) Library", "Opened your \(subj.name) Library. Which topic would you like to jump into?", followUps: sampleChapters)
            }
            return reply(nil, "I couldn't find a subject matching \(subjectName).")

        case .openChapterNumber(let num):
            if store.openChapterByNumber(num) {
                if let ch = store.voiceTargetChapter {
                    activeDiscussionChapter = ch
                    activeDiscussionTopic = ch.title
                    return reply("Opened Chapter \(num): \(ch.title)", "Opened \(ch.title)! Which method sounds best to you right now?", methodTopic: ch.title, methodSubject: activeDiscussionSubject)
                }
                return reply("Opened Chapter \(num)", "Opened Chapter \(num).")
            }
            return reply(nil, "Chapter \(num) wasn't found in your active books.")

        case .openTopicOrChapter(let query), .interactiveTopicSession(let query):
            if let subj = LearningService.ensureSubjectByName(query, in: store) {
                store.openVoiceSubject(subj)
                activeDiscussionSubject = subj.name
                let sampleChapters = store.books(for: subj).flatMap(\.chapters).prefix(3).map(\.title)
                return reply("Opened \(subj.name)", "Opened \(subj.name). Pick a topic or say its name to get started!", followUps: sampleChapters)
            }
            if store.openVoiceBook(matching: query) {
                return reply("Opened \(query)", "Opened \(query).")
            }
            if let resolved = LearningService.resolveSubjectAndChapter(matching: query, in: store) {
                store.selectedTab = .library
                store.voiceTargetSubjectID = resolved.subject.id
                store.voiceTargetBook = store.books(for: resolved.subject).first
                store.voiceTargetChapter = resolved.chapter
                store.voiceTargetWorkspaceTab = .notes
                let label = resolved.topicTitle ?? resolved.chapter.title
                store.voiceSelectedTopicTitle = label
                store.voiceNavigationNonce = UUID()

                activeDiscussionTopic = label
                activeDiscussionSubject = resolved.subject.name
                activeDiscussionChapter = resolved.chapter
                isDeepChatActive = false

                return reply(
                    "Opened \(label) (\(resolved.subject.name))",
                    "We're on \(label) in \(resolved.subject.name). Choose Flashcards, Oral Quiz, Explain It Back, or Summarize.",
                    methodTopic: label,
                    methodSubject: resolved.subject.name
                )
            }
            return reply(nil, "I couldn't find \(query) in your Library. Open a chapter and import material covering this topic.")

        case .startAIChatOnTopic(let topicQuery):
            let resolved = LearningService.resolveSubjectAndChapter(matching: topicQuery ?? activeDiscussionTopic, in: store)
            let chapter = resolved?.chapter ?? activeDiscussionChapter ?? store.voiceTargetChapter
            let topic = topicQuery?.capitalized ?? resolved?.topicTitle ?? activeDiscussionTopic ?? chapter?.title ?? "this topic"
            if let resolved {
                activeDiscussionChapter = resolved.chapter
                activeDiscussionSubject = resolved.subject.name
            }
            activeDiscussionTopic = topic
            guard let chapter else { return reply(nil, "Open a chapter first, then I can chat about it.") }
            deepChat = DeepChatSession(topic: topic, notes: store.combinedNotesText(forChapter: chapter.id), chapterTitle: chapter.title)
            isDeepChatActive = true
            return reply(
                "Deep chat · \(topic)",
                "Let's go deep on \(topic). Ask me anything about it, like why it works, an example, or to explain it more simply. I'll answer from your notes.",
                followUps: ["Explain it simply", "Why does this matter?", "Give an example", "Quiz me on \(topic)"]
            )

        case .exitDeepChat:
            deepChat = nil
            isDeepChatActive = false
            return reply("Deep chat ended", "Okay, back to your notes. Want flashcards or a quiz on \(activeDiscussionTopic ?? "this chapter")?",
                         followUps: ["Flashcards for \(activeDiscussionTopic ?? "this chapter")", "Quiz me on \(activeDiscussionTopic ?? "this chapter")"])

        // Learning & Topic Explanations (Scenario B + Library context)
        case .explainTopic(let query, let useCurrent):
            let resolved = useCurrent
                ? LearningService.resolveSubjectAndChapter(matching: activeDiscussionChapter?.title ?? store.voiceTargetChapter?.title, in: store)
                : LearningService.resolveSubjectAndChapter(matching: query, in: store)

            if let resolved {
                if !useCurrent {
                    store.selectedTab = .library
                    store.voiceTargetSubjectID = resolved.subject.id
                    store.voiceTargetBook = store.books(for: resolved.subject).first
                    store.voiceTargetChapter = resolved.chapter
                    store.voiceTargetWorkspaceTab = .notes
                    store.voiceSelectedTopicTitle = resolved.topicTitle ?? query?.capitalized ?? resolved.chapter.title
                    store.voiceNavigationNonce = UUID()
                }
                activeDiscussionChapter = resolved.chapter
                activeDiscussionSubject = resolved.subject.name
                activeDiscussionTopic = resolved.topicTitle ?? query?.capitalized ?? resolved.chapter.title
                isDeepChatActive = true

                // Explanations are a conversation: the same engine as deep chat, so "why?" and "go deeper" continue from here.
                let topicName = query ?? resolved.topicTitle ?? resolved.chapter.title
                let chat = DeepChatSession(topic: topicName, notes: store.combinedNotesText(forChapter: resolved.chapter.id), chapterTitle: resolved.chapter.title)
                deepChat = chat
                let answer = await chat.respond(to: "Explain \(topicName)")
                dispatch(.focusTopicContent(title: topicName, summary: answer.text))
                return reply(
                    answer.mode == .fromNotes ? "Explained \(topicName)" : "Not in your notes",
                    answer.text,
                    methodTopic: answer.mode == .fromNotes ? topicName : nil,
                    methodSubject: resolved.subject.name,
                    followUps: answer.followUps
                )
            }
            let fallback = await AppleIntelligenceService.answerStudyQuestion(
                question: "Explain \(query ?? "this concept")",
                chapterTitle: store.studentClass.fullLabel,
                notesContext: ""
            )
            return reply("Explained Topic", fallback.answer, followUps: ["Go deeper step by step", "Give an example"])

        case .summarizeCurrentNotes:
            dispatch(.selectWorkspaceTab(.notes))
            let chapter = activeDiscussionChapter ?? store.voiceTargetChapter
            let text = chapter.map { store.combinedNotesText(forChapter: $0.id) } ?? ""
            let effectiveContext: String
            if !text.isEmpty {
                effectiveContext = text
            } else {
                effectiveContext = ""
            }
            let summary = await AppleIntelligenceService.answerStudyQuestion(
                question: "Give a crisp 3-point summary of these chapter notes.",
                chapterTitle: chapter?.title ?? activeDiscussionTopic ?? "Current Notes",
                notesContext: effectiveContext
            )
            return reply(
                "Summarized Notes",
                summary.answer,
                methodTopic: activeDiscussionTopic ?? chapter?.title,
                methodSubject: activeDiscussionSubject,
                followUps: ["Quiz me on this", "Make flashcards", "AI deep chat"]
            )

        case .showLearningContent(let query):
            if let resolved = LearningService.resolveSubjectAndChapter(matching: query, in: store) {
                store.selectedTab = .library
                store.voiceTargetSubjectID = resolved.subject.id
                store.voiceTargetBook = store.books(for: resolved.subject).first
                store.voiceTargetChapter = resolved.chapter
                store.voiceTargetWorkspaceTab = .notes
                store.voiceNavigationNonce = UUID()
                activeDiscussionChapter = resolved.chapter
                activeDiscussionTopic = resolved.topicTitle ?? resolved.chapter.title
                activeDiscussionSubject = resolved.subject.name
                return reply("Opened \(resolved.chapter.title)", "Showing notes & key concepts for \(resolved.chapter.title).", methodTopic: resolved.chapter.title, methodSubject: resolved.subject.name)
            }
            return reply(nil, "Open a subject or tell me which topic you'd like to explore!")

        case .generateMindMap(let topic, let useCurrent):
            let resolved = LearningService.resolveSubjectAndChapter(matching: useCurrent ? activeDiscussionTopic : topic, in: store)
            if let resolved {
                voiceGuidedSession = true
                store.triggerVoicePracticeLaunch(
                    format: .mindMap,
                    subjectID: resolved.subject.id,
                    chapterID: resolved.chapter.id,
                    topicQuery: topic ?? activeDiscussionTopic
                )
                return reply("Opened Mind Map", "Opening concept mind map for \(resolved.chapter.title).", oralAutoRead: true)
            } else if case .chapterWorkspace = screenContext {
                dispatch(.selectWorkspaceTab(.mindMaps))
                return reply("Opened Mind Maps", "Showing mind maps for this chapter.")
            }
            return reply(nil, "Tell me which topic you'd like a mind map for.")

        // Practice Launches (Scenarios C & E)
        case .startQuiz(let topic, let count, let isOral, let harder):
            let target = topic ?? activeDiscussionTopic
            let resolved = LearningService.resolveSubjectAndChapter(matching: target, in: store)
            guard let resolved else {
                return reply(nil, "Which chapter or topic should I quiz you on?")
            }
            isDeepChatActive = false
            voiceGuidedSession = true
            store.triggerVoicePracticeLaunch(
                format: .quiz,
                subjectID: resolved.subject.id,
                chapterID: resolved.chapter.id,
                topicQuery: target ?? resolved.topicTitle,
                questionCount: count,
                isOral: isOral || isHUDExpanded || isContinuousMode,
                harder: harder
            )
            let label = target?.capitalized ?? resolved.topicTitle ?? resolved.chapter.title
            let modeTag = isOral ? "Oral Quiz" : "Quiz"
            return reply("Started \(count)-Q \(modeTag) on \(label)", "Starting a \(count)-question quiz on \(label).", oralAutoRead: true)

        case .startFlashcards(let topic, let count):
            let target = topic ?? activeDiscussionTopic
            if let resolved = LearningService.resolveSubjectAndChapter(matching: target, in: store) {
                isDeepChatActive = false
                voiceGuidedSession = true
                let requestedCount = max(12, count)
                if store.flashcards(forChapter: resolved.chapter.id).isEmpty {
                    store.generateFlashcards(for: resolved.chapter, count: requestedCount, focus: .balanced)
                }
                store.triggerVoicePracticeLaunch(
                    format: .flashcards,
                    subjectID: resolved.subject.id,
                    chapterID: resolved.chapter.id,
                    topicQuery: target,
                    questionCount: requestedCount
                )
                return reply("Opened Flashcards", "Opened flashcards for \(target?.capitalized ?? resolved.chapter.title).", oralAutoRead: true)
            }
            return reply(nil, "Choose a chapter first or tell me a topic for flashcards.")

        case .startFeynman(let topic):
            let target = topic ?? activeDiscussionTopic
            if let resolved = LearningService.resolveSubjectAndChapter(matching: target, in: store) {
                isDeepChatActive = false
                voiceGuidedSession = true
                store.triggerVoicePracticeLaunch(
                    format: .explainIt,
                    subjectID: resolved.subject.id,
                    chapterID: resolved.chapter.id,
                    topicQuery: target
                )
                return reply("Started Explain It Back", "Opening Explain It Back for \(resolved.chapter.title).", oralAutoRead: true)
            }
            return reply(nil, "Which chapter would you like to explain back?")

        // Active Quiz Actions
        case .askAnotherQuizQuestion:
            dispatch(.askAnotherQuizQuestion)
            return reply("Added Fresh Question", "Added a new question for you.")
        case .explainWhyAnswerWasWrong:
            if case .quiz = screenContext {
                dispatch(.explainWrongQuizAnswer)
                return reply("Explaining Answer", nil, oralAutoRead: true)
            } else if let cached = lastWrongQuestionExplanation {
                return reply("Explained Mistake", cached)
            }
            return reply(nil, "Complete a quiz question first and I'll explain why the answer was right or wrong.")
        case .makeQuizHarder:
            dispatch(.makeQuizHarder)
            return reply("Upgraded Difficulty", "Switched upcoming questions to harder CBSE application level.")
        case .switchToOralPractice:
            if case .quiz = screenContext {
                dispatch(.switchQuizToOralMode)
                return reply("Switched to Oral Quiz", nil, oralAutoRead: true)
            }
            if let resolved = LearningService.resolveSubjectAndChapter(matching: activeDiscussionTopic, in: store) {
                store.triggerVoicePracticeLaunch(
                    format: .quiz,
                    subjectID: resolved.subject.id,
                    chapterID: resolved.chapter.id,
                    questionCount: 5,
                    isOral: true
                )
                return reply("Switched to Oral Quiz", "Starting oral practice quiz.", oralAutoRead: true)
            }
            return reply(nil, "Starting oral practice.")
        case .selectQuizOption(let idx):
            dispatch(.selectQuizOption(idx))
            let letters = ["A", "B", "C", "D"]
            let letter = letters.indices.contains(idx) ? letters[idx] : "\(idx + 1)"
            return reply("Selected Option \(letter)", "Selected Option \(letter). Say Check Answer when ready.")
        case .matchSpokenQuizAnswer(let text):
            dispatch(.matchQuizAnswerByText(text))
            return reply("Matched Answer", nil, oralAutoRead: true)
        case .checkQuizAnswer:
            dispatch(.checkQuizAnswer)
            return reply("Checked Answer", nil, oralAutoRead: true)
        case .nextQuizQuestion:
            dispatch(.nextQuizQuestion)
            return reply("Next Question", nil, oralAutoRead: true)
        case .reviewWrongQuestions:
            dispatch(.reviewWrongQuizQuestions)
            return reply("Reviewing Wrong Questions", "Loaded only your missed questions.")
        case .readQuestionAloud:
            dispatch(.readQuestion)
            return reply("Reading Question", nil, oralAutoRead: true)

        // Active Flashcard Actions
        case .readCardAloud:
            dispatch(.readCard)
            return reply("Reading Card", nil, oralAutoRead: true)
        case .flipCard(let toBack):
            dispatch(.flipCard(toBack: toBack))
            return reply("Flipped Card", nil, oralAutoRead: true)
        case .evaluateFlashcardAnswer(let spoken):
            dispatch(.evaluateFlashcardSpokenAnswer(spoken))
            return reply("Checked Spoken Answer", nil, oralAutoRead: true)
        case .rateCard(let rating):
            dispatch(.rateCard(rating))
            return reply("Rated \(rating.rawValue)", nil, oralAutoRead: true)
        case .bookmarkCard:
            dispatch(.bookmarkCard)
            return reply("Bookmarked Card", "Updated card bookmark.")
        case .restartFlashcards:
            dispatch(.restartFlashcards)
            return reply("Restarted Deck", "Restarted flashcard deck.")

        // Explain It / Written Practice Actions
        case .dictateAnswer(let chunk):
            dispatch(.dictateText(chunk))
            return reply("Added Written Answer", "Added to your written response.")
        case .clearDictation:
            dispatch(.clearDictation)
            return reply("Cleared Answer", "Cleared your response.")
        case .startSpeakingStage:
            dispatch(.startSpeaking)
            return reply("Voice Stage Active", "Speak your explanation aloud now.")
        case .submitFeynmanOrWritten:
            dispatch(.submitExplainIt)
            return reply("Evaluated Response", nil, oralAutoRead: true)
        case .saveMissedCards:
            dispatch(.saveMissedCards)
            return reply("Saved Missed Cards", "Saved missed concepts as flashcards.")
        case .retryExplainIt:
            dispatch(.retryExplainIt)
            return reply("Restarted Explain It", "Ready for another attempt.")

        // Mind Map Actions
        case .buildMindMapFromReview:
            dispatch(.buildMindMapFromReview)
            return reply("Built Mind Map", nil, oralAutoRead: true)
        case .readMindMapOverview:
            dispatch(.readMindMapOverview)
            return reply("Reading Mind Map", nil, oralAutoRead: true)
        case .focusMindMapBranch(let idx, let query):
            dispatch(.focusMindMapBranch(index: idx, query: query))
            return reply("Focused Branch", nil, oralAutoRead: true)
        case .nextMindMapBranch:
            dispatch(.nextMindMapBranch)
            return reply("Next Branch", nil, oralAutoRead: true)
        case .collapseMindMapBranch:
            dispatch(.collapseMindMapBranch)
            return reply("Collapsed Branch", "Back to mind map overview.")
        case .addMindMapNode(let title):
            dispatch(.addMindMapNode(title))
            return reply("Added Node: \(title)", "Added node \(title) to your mind map.")
        case .saveMindMap:
            dispatch(.saveMindMap)
            return reply("Saved Mind Map", "Saved mind map and updated revision progress.")

        // Revision & Study Planning (Scenario D + Home context)
        case .switchWorkspaceTab(let tab):
            dispatch(.selectWorkspaceTab(tab))
            return reply("Opened \(tab.rawValue)", "Switched to \(tab.rawValue).")

        case .showDueReviews:
            store.selectedTab = .home
            return reply("Checked Due Reviews", LearningService.dueReviewsReport(in: store))

        case .startShortRevision(let minutes):
            if let rec = LearningService.buildShortRevisionPlan(minutes: minutes, store: store) {
                store.triggerVoicePracticeLaunch(
                    format: .quiz,
                    subjectID: rec.subject.id,
                    chapterID: rec.chapter.id,
                    topicQuery: rec.chapter.title,
                    questionCount: rec.suggestedQuestionCount,
                    isOral: true
                )
                return reply(
                    "Started \(minutes)-Min Revision (\(rec.chapter.title))",
                    "\(rec.reason) Starting a \(rec.suggestedQuestionCount)-question quick oral revision now.",
                    oralAutoRead: true
                )
            }
            return reply(nil, "Add a subject first in Library so I can build a short revision plan.")

        case .continuePreviousRevision:
            if let last = store.studiedTopics.first {
                let subj = store.activeSubjects.first(where: { $0.id == last.subjectID }) ?? store.activeSubjects.first
                let format: PracticeFormat = last.modeLabel == "Quiz" ? .quiz : (last.modeLabel == "Mind Map" ? .mindMap : .flashcards)
                store.triggerVoicePracticeLaunch(format: format, subjectID: subj?.id, chapterID: last.chapterID)
                return reply("Resumed \(last.chapterTitle)", "Continuing your previous \(last.modeLabel) session on \(last.chapterTitle).")
            }
            if let rec = LearningService.buildShortRevisionPlan(minutes: 10, store: store) {
                store.triggerVoicePracticeLaunch(format: .flashcards, subjectID: rec.subject.id, chapterID: rec.chapter.id)
                return reply("Started \(rec.chapter.title)", "You haven't started a session yet — opening \(rec.chapter.title) flashcards to begin.")
            }
            return reply(nil, "Open Library to start your first topic.")

        case .showWeakTopics:
            return reply("Checked Weak Topics", LearningService.weakTopicsReport(in: store), followUps: ["Revise with me", "Quiz me on this chapter"])

        case .showSubjectProgress:
            return reply("Checked Subject Progress", LearningService.subjectProgressReport(in: store), followUps: ["Show weak topics", "What should I study today?"])

        case .showTodaysStudyPlan:
            store.selectedTab = .home
            let due = store.dueFlashcardCount(on: Date())
            if let rec = LearningService.buildShortRevisionPlan(minutes: 10, store: store) {
                let msg = due > 0
                    ? "Today's study plan: you have \(due) FSRS flashcards due. Next recommended activity: revise \(rec.chapter.title) in \(rec.subject.name). Pick a method or tap Revise with me!"
                    : "Today's study plan: focus on \(rec.chapter.title) in \(rec.subject.name) (10 minutes recommended). Want Flashcards, a Quiz, or AI Deep Chat?"
                activeDiscussionTopic = rec.chapter.title
                activeDiscussionSubject = rec.subject.name
                activeDiscussionChapter = rec.chapter
                return reply("Opened Study Plan", msg, methodTopic: rec.chapter.title, methodSubject: rec.subject.name)
            }
            return reply("Opened Study Plan", "Check your Revision Schedule on Home or add subjects in Library.")

        case .markTopicCompleted:
            if case .chapterWorkspace = screenContext {
                dispatch(.markTopicCompleted)
                return reply("Marked Topic Completed", "Marked this topic as completed in your analytics.")
            }
            if let ch = activeDiscussionChapter ?? store.voiceTargetChapter {
                let subj = store.activeSubjects.first(where: { $0.id == ch.subjectID }) ?? SubjectItem(id: ch.subjectID, name: "Study", subtitleSummary: "", iconAssetName: "SubjectBookIcon")
                store.recordPracticeCompletion(subject: subj, chapter: ch, modeLabel: "Revision", recallScore: 90, minutesSpent: 10)
                return reply("Completed \(ch.title)", "Marked \(ch.title) as completed.")
            }
            return reply(nil, "Open a chapter or complete a session to mark it completed.")

        case .askFollowUpQuestion(let question):
            let ch = activeDiscussionChapter ?? store.voiceTargetChapter
            let topicName = activeDiscussionTopic ?? store.voiceSelectedTopicTitle ?? ch?.title ?? store.studentClass.fullLabel
            let savedNotes = ch.map { store.combinedNotesText(forChapter: $0.id) } ?? ""
            let context = savedNotes

            // A question outside an open deep chat starts one, so the next "why?" or "go deeper" has something to continue.
            if deepChat == nil, let ch {
                deepChat = DeepChatSession(topic: topicName, notes: context, chapterTitle: ch.title)
            }
            guard let chat = deepChat else {
                return reply(nil, UploadedStudyContent.importMessage)
            }
            isDeepChatActive = true
            let answer = await chat.respond(to: question, allowGeneral: DeepChatSession.wantsBeyondNotes(question))
            let badge: String
            switch answer.mode {
            case .fromNotes: badge = answer.sources.isEmpty ? "From your notes" : "From your notes · \(answer.sources.joined(separator: ", "))"
            case .notCovered: badge = "Not in your notes"
            case .beyondNotes: badge = "Beyond your notes"
            }
            return reply(badge, answer.text, followUps: answer.followUps)

        case .clarify(let message):
            lastErrorMessage = message
            return reply(nil, message, followUps: sourceTopicSuggestions)
        }
    }

    // MARK: - Audio Capture Setup

    private func beginAudioRecognition() async {
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else {
            isListening = false
            if isStandbyWakeListening { isStandbyWakeListening = false; wakeWordNotice = "Allow the microphone to use \"Hey Buddy\"."; return }
            isHUDExpanded = true
            micUnavailableNotice = "Microphone permission required. Use Settings or type commands below."
            return
        }

        guard let recognizer, recognizer.isAvailable else {
            isListening = false
            if isStandbyWakeListening { isStandbyWakeListening = false; return }
            isHUDExpanded = true
            micUnavailableNotice = "Speech recognizer unavailable on this device. Use typed commands below."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            let options: AVAudioSession.CategoryOptions = isStandbyWakeListening ? [.defaultToSpeaker, .mixWithOthers, .allowBluetoothA2DP] : [.defaultToSpeaker, .duckOthers, .allowBluetoothA2DP]
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: options)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let engine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            request.taskHint = .dictation
            request.contextualStrings = [
                "Buddy", "Hey Buddy", "Photosynthesis", "Life Processes", "Chlorophyll", "Stomata", "Guard cells",
                "Chemical Reactions", "Electricity", "Ohm's Law", "Quadratic Equations",
                "Linear Equations", "Nationalism in India", "Resources and Development",
                "Flashcards", "Quiz", "Explain It Back", "Summarize",
                "Mind Map", "Oral Quiz", "Option A", "Option B", "Option C", "Option D",
                "Again", "Hard", "Medium", "Good", "Easy", "Check answer", "Next question"
            ]
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }

            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else {
                isListening = false
                if isStandbyWakeListening { isStandbyWakeListening = false; return }
                isHUDExpanded = true
                micUnavailableNotice = "No active microphone detected on Simulator — type voice commands below or tap any Quick Action."
                return
            }

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }

            engine.prepare()
            try engine.start()

            self.audioEngine = engine
            self.recognitionRequest = request
            self.isListening = true
            self.lastDispatchedRawTranscript = ""
            if !isStandbyWakeListening {
                liveTranscript = ""
                // One request, like Siri: if nothing is said for 8 seconds the microphone closes and Buddy waits for "Hey Buddy" again.
                listenWindowTask?.cancel()
                if !isContinuousMode {
                    listenWindowTask = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(8))
                        guard let self, !Task.isCancelled, self.isListening, !self.isStandbyWakeListening,
                              !self.isContinuousMode, self.liveTranscript.isEmpty else { return }
                        self.stopListening()
                        self.restartStandbyAfterDelay()
                        self.scheduleAutoCollapse()
                    }
                }
            }
            if isStandbyWakeListening {
                standbyRefreshTask?.cancel()
                standbyRefreshTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(50))
                    guard let self, !Task.isCancelled, self.isStandbyWakeListening else { return }
                    self.startWakeWordStandby()
                }
            }

            self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        let standby = self.isStandbyWakeListening
                        // Ambient speech heard during standby is never shown or kept.
                        if !standby { self.liveTranscript = text }

                        // Standby: wake on "Hey Buddy", then take ONE request ("Hey Buddy, quiz me on respiration") and go back to waiting.
                        if standby {
                            if let command = WakePhrase.match(text) {
                                self.standbyRefreshTask?.cancel()
                                self.debounceTask?.cancel()
                                self.collapseTask?.cancel()
                                self.isContinuousMode = false
                                self.isStandbyWakeListening = false
                                self.isHUDExpanded = true
                                self.lastDispatchedRawTranscript = text
                                self.liveTranscript = command
                                if command.split(whereSeparator: \.isWhitespace).count >= 2 {
                                    self.submitSpokenOrTypedCommand(command)
                                } else {
                                    self.speak("Yes?", resumeAfter: true)
                                }
                            } else if result.isFinal {
                                self.restartStandbyAfterDelay()
                            }
                            return
                        }

                        if result.isFinal {
                            self.debounceTask?.cancel()
                            if text != self.lastDispatchedRawTranscript {
                                self.lastDispatchedRawTranscript = text
                                self.submitSpokenOrTypedCommand(text)
                            }
                        } else {
                            self.scheduleSilenceExecution(for: text)
                        }
                    }
                    if error != nil && self.isStandbyWakeListening && self.isWakeWordEnabled {
                        self.restartStandbyAfterDelay()
                    } else if error != nil && self.isListening && self.liveTranscript.isEmpty {
                        self.teardownAudioEngine()
                        self.isListening = false
                        if self.isContinuousMode && !self.isPaused && self.idleRestarts < 2 {
                            // The recognizer gives up after a quiet stretch; carry on listening instead of going silent.
                            self.idleRestarts += 1
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(300))
                                if self.isContinuousMode && !self.isListening && !self.isSpeaking && !self.isPaused { self.startListening() }
                            }
                        } else {
                            // Nobody is talking: stop listening instead of keeping the microphone open.
                            self.isContinuousMode = false
                            self.micUnavailableNotice = "I stopped listening. Tap the mic to continue."
                        }
                    }
                }
            }
        } catch {
            isListening = false
            if isStandbyWakeListening { isStandbyWakeListening = false; return }
            isHUDExpanded = true
            micUnavailableNotice = "Microphone capture unavailable here — type commands below to operate Reviso."
        }
    }

    private func scheduleSilenceExecution(for text: String) {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            // Answering a flashcard needs thinking pauses; commands can fire quickly.
            var window = 950
            if let self, case .flashcards(_, let isFlipped, let complete) = self.screenContext, !isFlipped, !complete { window = 2200 }
            try? await Task.sleep(for: .milliseconds(window))
            guard !Task.isCancelled, let self else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != self.lastDispatchedRawTranscript else { return }
            self.lastDispatchedRawTranscript = trimmed
            self.submitSpokenOrTypedCommand(trimmed)
        }
    }

    private func teardownAudioEngine() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
    }

    private func stripWakeWordPrefix(_ text: String) -> String {
        let pattern = #"^(?:hey|ok|okay|hi)?\s*buddy[\s,:-]*"#
        return text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractCommandAfterWakeWord(in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"\bbuddy\b[\s,:-]*(.*)$"#, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func dispatch(_ action: VoiceDispatchedAction) {
        latestCommand = VoiceCommandEnvelope(action: action)
    }
}
