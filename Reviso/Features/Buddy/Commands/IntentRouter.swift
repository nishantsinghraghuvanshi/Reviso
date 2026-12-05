import Foundation

// MARK: - Student Context Service

struct StudentContextSnapshot: Equatable {
    var screenContext: VoiceScreenContext
    var selectedSubjectName: String?
    var selectedChapterTitle: String?
    var selectedTopicTitle: String?
    var dueReviewsCount: Int
    var lastWrongExplanation: String?
    var isDeepChatActive: Bool = false
    var activeDiscussionTopic: String? = nil

    var summaryLabel: String {
        switch screenContext {
        case .quiz(let ch, _, _, let complete):
            return complete ? "Quiz Complete · \(ch)" : "Quiz · \(ch)"
        case .flashcards(let ch, _, _):
            return "Flashcards · \(ch)"
        case .explainIt(let ch, _):
            return "Explain It Back · \(ch)"
        case .mindMap(let ch, _, _):
            return "Mind Map · \(ch)"
        case .chapterWorkspace(let ch, let tab):
            return "\(selectedSubjectName ?? "Chapter") › \(ch) › \(tab.rawValue)"
        case .bookDetail(let book, _):
            return "Library › \(book)"
        case .library:
            return selectedSubjectName.map { "Library › \($0)" } ?? "Library"
        case .practiceSetup:
            return "Practice Hub"
        case .home:
            return "Home Dashboard"
        case .profile:
            return "Profile & Analytics"
        }
    }
}

// MARK: - Structured Intents (No Arbitrary State Mutation)

enum StudyBuddyIntent: Equatable {
    // Assistant Controls
    case pauseListening
    case resumeListening
    case stopListening
    case stopSpeaking
    case replayLastResponse
    case enableContinuousMode
    case confirmPendingAction
    case cancelPendingAction

    // Navigation
    case openHome
    case openLibrary
    case openPractice
    case openProfile
    case goBack
    case openSubject(String)
    case openChapterNumber(Int)
    case openTopicOrChapter(String)
    case interactiveTopicSession(String)
    case startAIChatOnTopic(String?)
    case exitDeepChat

    // Learning
    case explainTopic(query: String?, useCurrentContext: Bool)
    case summarizeCurrentNotes
    case showLearningContent(String?)
    case generateMindMap(topic: String?, useCurrentContext: Bool)

    // Practice
    case startQuiz(topic: String?, count: Int, isOral: Bool, harder: Bool)
    case startFlashcards(topic: String?, count: Int)
    case startFeynman(topic: String?)
    case askAnotherQuizQuestion
    case explainWhyAnswerWasWrong
    case makeQuizHarder
    case switchToOralPractice
    case selectQuizOption(Int)
    case matchSpokenQuizAnswer(String)
    case checkQuizAnswer
    case nextQuizQuestion
    case reviewWrongQuestions
    case readQuestionAloud
    case readCardAloud
    case flipCard(toBack: Bool?)
    case evaluateFlashcardAnswer(String)
    case rateCard(ReviewRating)
    case bookmarkCard
    case restartFlashcards
    case dictateAnswer(String)
    case clearDictation
    case submitFeynmanOrWritten
    case startSpeakingStage
    case saveMissedCards
    case retryExplainIt
    case buildMindMapFromReview
    case readMindMapOverview
    case focusMindMapBranch(index: Int?, query: String?)
    case nextMindMapBranch
    case collapseMindMapBranch
    case addMindMapNode(String)
    case saveMindMap

    // Workspace Tabs & Revision / Study Plan
    case switchWorkspaceTab(ChapterWorkspaceTab)
    case showDueReviews
    case startShortRevision(minutes: Int)
    case continuePreviousRevision
    case showWeakTopics
    case showSubjectProgress
    case showTodaysStudyPlan
    case markTopicCompleted
    case requestConfirmationRequired(actionDescription: String)
    case askFollowUpQuestion(String)
    case clarify(String)
}

// MARK: - Modular Intent Router (Supports Sequential Multi-Action Clauses)

enum IntentRouter {
    static func parseSequential(_ rawUtterance: String, context: StudentContextSnapshot, hasPendingConfirmation: Bool) -> [StudyBuddyIntent] {
        let trimmed = rawUtterance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let normalized = trimmed.lowercased().replacingOccurrences(of: "’", with: "'")

        // Pending confirmation handling
        if hasPendingConfirmation {
            if ["yes", "confirm", "do it", "proceed", "yes please", "sure"].contains(normalized) {
                return [.confirmPendingAction]
            }
            if ["no", "cancel", "never mind", "stop", "don't"].contains(normalized) {
                return [.cancelPendingAction]
            }
        }

        // Destructive safety guard
        if normalized.contains("delete all") || normalized.contains("reset data") || normalized.contains("clear all notes") || normalized.contains("wipe") {
            return [.requestConfirmationRequired(actionDescription: "delete your saved study data")]
        }

        // Direct dictation / note entry should NOT be split on commas
        if normalized.hasPrefix("dictate ") || normalized.hasPrefix("write ") || normalized.hasPrefix("my answer is ") {
            return [parseSingleClause(trimmed, context: context)]
        }

        // A spoken flashcard answer is one thing: commas, "then" and "and" inside it must not split it into commands.
        if case .flashcards(_, let isFlipped, let complete) = context.screenContext, !isFlipped, !complete,
           isSpokenFlashcardAnswer(normalized) {
            return [parseSingleClause(trimmed, context: context)]
        }

        // Split compound multi-step commands ("Open my Science Library, select Photosynthesis and start an oral quiz")
        let clauses = splitCompoundClauses(trimmed)
        if clauses.count > 1 {
            return clauses.map { parseSingleClause($0, context: context) }
        }
        return [parseSingleClause(trimmed, context: context)]
    }

    /// True for an utterance long enough to be an answer (more than four words) that does not start like a command.
    static func isSpokenFlashcardAnswer(_ lowercased: String) -> Bool {
        guard lowercased.split(whereSeparator: \.isWhitespace).count > 4 else { return false }
        let commandStarts = ["open ", "go to ", "start ", "quiz ", "show ", "switch ", "read ", "repeat ", "flip ", "mark ", "bookmark ", "restart ", "stop ", "exit "]
        return !commandStarts.contains { lowercased.hasPrefix($0) }
    }

    static func cleanedFlashcardAnswer(_ raw: String) -> String {
        let answer = raw
            .replacingOccurrences(of: "my answer is ", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "the answer is ", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "it is ", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return answer.isEmpty ? raw : answer
    }

    private static func splitCompoundClauses(_ input: String) -> [String] {
        // First split on explicit sequencing punctuation/words: ", " / " and then " / " then "
        let pre = input
            .replacingOccurrences(of: ", and then ", with: " | ")
            .replacingOccurrences(of: " and then ", with: " | ")
            .replacingOccurrences(of: ", then ", with: " | ")
            .replacingOccurrences(of: " then ", with: " | ")
            .replacingOccurrences(of: ", ", with: " | ")
            .replacingOccurrences(of: "; ", with: " | ")

        let stage1 = pre.components(separatedBy: " | ")
        var finalClauses: [String] = []
        let actionVerbs = ["select ", "open ", "start ", "give ", "explain ", "show ", "switch ", "make ", "quiz ", "revise ", "create ", "go to ", "generate ", "check "]

        for part in stage1 {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            // Split on " and " ONLY if the right side starts with an action verb (so "Resources and Development" stays intact!)
            if let range = trimmed.range(of: " and ", options: .caseInsensitive) {
                let left = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let right = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rightLower = right.lowercased()
                if actionVerbs.contains(where: { rightLower.hasPrefix($0) }) {
                    if !left.isEmpty { finalClauses.append(left) }
                    if !right.isEmpty { finalClauses.append(right) }
                    continue
                }
            }
            finalClauses.append(trimmed)
        }
        return finalClauses
    }

    private static func parseSingleClause(_ raw: String, context: StudentContextSnapshot) -> StudyBuddyIntent {
        let lower = normalizeVoiceArtifacts(
            raw.lowercased()
                .replacingOccurrences(of: "’", with: "'")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )

        // 1. Assistant Meta Controls
        if containsAny(lower, ["stop listening", "close voice", "close buddy", "turn off mic"]) { return .stopListening }
        if containsAny(lower, ["pause voice", "pause listening", "pause mic"]) { return .pauseListening }
        if containsAny(lower, ["resume voice", "resume listening"]) { return .resumeListening }
        if containsAny(lower, ["stop speaking", "be quiet", "mute", "silence"]) { return .stopSpeaking }
        if containsAny(lower, ["replay", "repeat last", "say that again"]) { return .replayLastResponse }
        if containsAny(lower, ["continuous mode", "keep listening", "hands free", "hands-free"]) { return .enableContinuousMode }

        // 2. Context-Aware Active Practice Commands
        if case .quiz(_, _, let hasChecked, let complete) = context.screenContext {
            if complete {
                if lower.contains("wrong") || lower.contains("review") { return .reviewWrongQuestions }
                if containsAny(lower, ["go back", "exit", "done"]) { return .goBack }
            }
            if containsAny(lower, ["why was my answer wrong", "why my answer was wrong", "explain why", "wrong answer"]) {
                return .explainWhyAnswerWasWrong
            }
            if containsAny(lower, ["another question", "ask me another", "new question", "more question"]) {
                return .askAnotherQuizQuestion
            }
            if containsAny(lower, ["more difficult", "harder", "increase difficulty", "tougher"]) {
                return .makeQuizHarder
            }
            if containsAny(lower, ["switch to oral", "oral practice", "oral quiz", "read aloud"]) {
                return .switchToOralPractice
            }
            if containsAny(lower, ["read question", "repeat question", "read options"]) {
                return .readQuestionAloud
            }
            if let opt = extractQuizOptionIndex(lower) {
                return .selectQuizOption(opt)
            }
            if containsAny(lower, ["check answer", "check it", "verify", "lock answer"]) && !hasChecked {
                return .checkQuizAnswer
            }
            if containsAny(lower, ["next question", "next", "continue", "submit quiz", "submit"]) {
                return hasChecked ? .nextQuizQuestion : .checkQuizAnswer
            }
            if !lower.hasPrefix("open ") && !lower.hasPrefix("go to ") && !hasChecked && lower.split(separator: " ").count <= 14 {
                // In oral quiz mode, let spoken text match either option letters or spoken answer phrases cleanly.
                return .matchSpokenQuizAnswer(raw)
            }
        }

        if case .flashcards(_, let isFlipped, let complete) = context.screenContext {
            if complete {
                if containsAny(lower, ["review", "restart", "again"]) { return .restartFlashcards }
                if containsAny(lower, ["done", "back", "exit"]) { return .goBack }
            }
            if containsAny(lower, ["read card", "read question", "repeat card", "repeat question"]) { return .readCardAloud }
            // Words like "good", "next", "medium" or "okay" appear inside real answers ("a transmission medium").
            // While the question is showing, anything sentence-length is the student's answer, not a command.
            if !complete && !isFlipped && isSpokenFlashcardAnswer(lower) { return .evaluateFlashcardAnswer(cleanedFlashcardAnswer(raw)) }
            if containsAny(lower, ["reveal", "flip card", "flip", "show answer"]) && !isFlipped { return .flipCard(toBack: true) }
            if containsAny(lower, ["flip back", "show question"]) && isFlipped { return .flipCard(toBack: false) }
            if containsAny(lower, ["mark again", "again", "forgot"]) && isFlipped { return .rateCard(.again) }
            if containsAny(lower, ["mark hard", "hard", "difficult"]) && isFlipped { return .rateCard(.hard) }
            if containsAny(lower, ["mark good", "mark medium", "medium", "good", "okay", "got it", "next card", "next"]) {
                return isFlipped ? .rateCard(.good) : .flipCard(toBack: true)
            }
            if containsAny(lower, ["mark easy", "easy", "simple"]) && isFlipped { return .rateCard(.easy) }
            if containsAny(lower, ["bookmark", "star card"]) { return .bookmarkCard }

            // If viewing card front and the student speaks an answer rather than a navigation command, evaluate it!
            let isNavigationPhrase = lower.hasPrefix("open ") || lower.hasPrefix("go to ") || lower == "home" || lower == "library" || lower == "practice" || lower == "back"
            if !complete && !isFlipped && !isNavigationPhrase {
                return .evaluateFlashcardAnswer(cleanedFlashcardAnswer(raw))
            }
        }

        if case .explainIt(_, let stage) = context.screenContext {
            if containsAny(lower, ["read question", "repeat question"]) { return .readQuestionAloud }
            if lower.hasPrefix("dictate ") || lower.hasPrefix("write ") || lower.hasPrefix("my answer is ") {
                let text = stripPrefix(raw, prefixes: ["dictate ", "Dictate ", "write ", "Write ", "my answer is ", "My answer is "])
                return .dictateAnswer(text)
            }
            if containsAny(lower, ["clear writing", "clear canvas"]) { return .clearDictation }
            if stage == 0 && containsAny(lower, ["start speaking", "skip writing", "speak answer"]) { return .startSpeakingStage }
            if containsAny(lower, ["submit", "check answer", "evaluate", "save response"]) { return .submitFeynmanOrWritten }
            if stage == 2 && containsAny(lower, ["save cards", "save flashcards", "save missed"]) { return .saveMissedCards }
            if stage == 2 && containsAny(lower, ["try again", "retry"]) { return .retryExplainIt }
        }

        if case .mindMap(_, let isReviewing, let hasFocused) = context.screenContext {
            if isReviewing && containsAny(lower, ["show mind map", "build mind map", "open mind map"]) {
                return .buildMindMapFromReview
            }
            if containsAny(lower, ["read mind map", "list branches", "overview"]) { return .readMindMapOverview }
            if let num = extractNumber(in: lower, requiresKeyword: "branch") {
                return .focusMindMapBranch(index: num - 1, query: nil)
            }
            if containsAny(lower, ["next branch", "next node"]) { return .nextMindMapBranch }
            if hasFocused && containsAny(lower, ["collapse", "go back", "show all"]) { return .collapseMindMapBranch }
            if lower.hasPrefix("add node ") || lower.hasPrefix("add branch ") {
                let title = stripPrefix(raw, prefixes: ["add node ", "Add node ", "add branch ", "Add branch "])
                return .addMindMapNode(title)
            }
            if containsAny(lower, ["save mind map", "save map"]) { return .saveMindMap }
            if lower.hasPrefix("focus ") || lower.hasPrefix("open branch ") {
                return .focusMindMapBranch(index: nil, query: stripPrefix(lower, prefixes: ["focus ", "open branch "]))
            }
        }

        // 3. Study Planning & Revision Scenarios (Scenario D + Home queries)
        if containsAny(lower, ["ten minutes", "10 minutes", "short revision", "quick revision", "help me revise", "find something to revise"]) {
            let mins = extractAnyInteger(from: lower) ?? 10
            return .startShortRevision(minutes: mins)
        }
        if containsAny(lower, ["what should i study", "today's study plan", "todays study plan", "study plan", "recommend"]) {
            return .showTodaysStudyPlan
        }
        if containsAny(lower, ["continue my previous", "continue previous", "continue revision", "resume revision"]) {
            return .continuePreviousRevision
        }
        if containsAny(lower, ["weak topic", "weak topics", "weak subject", "where am i weak", "struggling"]) {
            return .showWeakTopics
        }
        if containsAny(lower, ["subject progress", "subject-wise progress", "my progress", "how am i doing", "readiness"]) {
            return .showSubjectProgress
        }
        // Greetings and "what can you do" get a useful answer instead of a lookup in the notes.
        let greeting = lower.trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
        if ["hello", "hi", "hey", "hello buddy", "hi buddy", "good morning", "good afternoon", "good evening", "help", "what can you do", "what can you do for me", "how can you help"].contains(greeting) {
            return .clarify("Hi! I can run flashcards, quiz you, take you through Explain It Back, open a mind map, or chat deeper about a topic from your notes. Try \"quiz me on respiration\" or \"flashcards of life processes\".")
        }
        if lower == "thanks" || lower == "thank you" || lower == "ok" || lower == "okay" || lower == "cool" {
            return .clarify("Anytime! Say a topic when you're ready for the next one.")
        }
        if containsAny(lower, ["revise with me", "let's revise", "lets revise", "help me revise", "revise something"]) {
            return .startShortRevision(minutes: 10)
        }
        if containsAny(lower, ["what's due", "whats due", "what is due", "due today", "due for revision", "due cards", "today's revision", "todays revision", "due reviews", "what do i have today", "what do i need to revise"]) {
            return .showDueReviews
        }
        if containsAny(lower, ["due for revision", "due cards", "today's revision", "todays revision", "due reviews"]) {
            return .showDueReviews
        }
        if containsAny(lower, ["mark completed", "mark topic completed", "complete chapter", "finished this chapter"]) {
            return .markTopicCompleted
        }

        // Deep chat is a conversation: questions stay in it, and the student can leave it explicitly.
        if context.isDeepChatActive {
            if containsAny(lower, ["exit deep chat", "end deep chat", "stop deep chat", "leave deep chat", "end chat", "stop chat", "that's all", "thats all", "back to my notes"]) {
                return .exitDeepChat
            }
            let leavesChat = containsAny(lower, ["flashcard", "quiz", "mind map", "explain it back", "open ", "go to ", "go home", "library", "practice", "oral", "test me"])
            if !leavesChat { return .askFollowUpQuestion(raw) }
        }

        // 4. Context-Aware Chapter & Practice Switching & Method Selection
        if lower == "ai chat" || lower == "deep chat" || containsAny(lower, ["ai deep chat", "deep chat", "chat deeper", "go deeper", "deep dive", "discuss this", "talk about it", "interactive chat", "chat about", "let's discuss", "lets discuss", "talk to me about", "i have a question about", "i have questions about"]) {
            let topic = extractTargetAfter(lower, markers: ["about ", "on ", "into ", "discuss "])
            return .startAIChatOnTopic(topic)
        }
        if containsAny(lower, ["summarize", "summarise", "summary of", "summarize these notes", "summarize this"]) {
            return .summarizeCurrentNotes
        }
        if containsAny(lower, ["explain this chapter", "explain this topic", "explain it to me", "explain this"]) {
            return .explainTopic(query: nil, useCurrentContext: true)
        }
        if lower.contains("mind map") {
            let topic = extractTargetAfter(lower, markers: ["mind map for ", "mind map on ", "mind map of ", "mind map about "])
            return .generateMindMap(topic: topic, useCurrentContext: topic == nil)
        }
        if lower.contains("flashcard") {
            let topic = extractTargetAfter(lower, markers: [
                "flashcards for ", "flashcard for ", "flashcards on ", "flashcard on ",
                "flashcards about ", "flashcard about ", "flashcards of ", "flashcard of ",
                "flashcards in ", "flashcard in "
            ])
            let count = extractAnyInteger(from: lower) ?? 15
            // "of that chapter", "of it", "of this" all mean the chapter already in focus.
            let resolved = topic.flatMap { ["this topic", "this chapter", "that chapter", "that topic", "the chapter", "this one", "that one", "it", "this", "that", "my chapter", "the topic"].contains($0.lowercased()) ? nil : $0 }
            return .startFlashcards(topic: resolved, count: count)
        }
        if containsAny(lower, ["feynman", "explain it session", "written practice", "explain it back"]) {
            let topic = extractTargetAfter(lower, markers: ["on ", "for ", "about "])
            return .startFeynman(topic: topic)
        }
        if containsAny(lower, ["quiz", "question", "questions", "test me", "test my knowledge", "oral"]) {
            let isOral = lower.contains("oral") || context.screenContext == .home || true
            let harder = containsAny(lower, ["hard", "difficult", "challenging"])
            let count = extractAnyInteger(from: lower) ?? 8
            let topic = extractTargetAfter(lower, markers: [
                "questions on ", "question on ", "questions for ", "question for ",
                "quiz for ", "quiz on ", "quiz about ", "test me on ", "on ", "for ", "about "
            ])
            return .startQuiz(topic: topic, count: count, isOral: isOral, harder: harder)
        }

        // 5. Learning Explanations ("Open Photosynthesis and explain it", "Explain Respiration")
        if lower.hasPrefix("explain ") || lower.hasPrefix("what is ") || lower.hasPrefix("teach me ") || lower.hasPrefix("tell me about ") {
            let topic = stripPrefix(lower, prefixes: ["explain ", "what is ", "teach me ", "tell me about "])
            return .explainTopic(query: topic, useCurrentContext: false)
        }
        if lower.hasPrefix("ask ") || lower.hasPrefix("why ") || lower.hasPrefix("how ") || lower.hasPrefix("give me an analogy") || lower.hasPrefix("give an example") || lower.hasPrefix("board exam") {
            return .askFollowUpQuestion(raw)
        }

        // 6. App Navigation & Topic Discovery Commands
        if containsAny(lower, ["go back", "previous screen", "return back"]) || lower == "back" { return .goBack }
        if containsAny(lower, ["open home", "go home", "go to home"]) || lower == "home" { return .openHome }
        if containsAny(lower, ["open profile", "my profile"]) { return .openProfile }
        if lower == "open library" || lower == "go to library" || lower == "library" || lower == "open my library" { return .openLibrary }
        if lower == "open practice" || lower == "go to practice" || lower == "practice" { return .openPractice }

        if let num = extractNumber(in: lower, requiresKeyword: "chapter") {
            return .openChapterNumber(num)
        }

        if lower.contains("science library") || lower == "open science" || lower == "select science" {
            return .openSubject("Science")
        }
        if lower.contains("social science library") || lower == "open social science" {
            return .openSubject("Social Science")
        }
        if lower.contains("math library") || lower.contains("mathematics library") || lower == "open math" || lower == "open mathematics" {
            return .openSubject("Mathematics")
        }
        if lower.contains("english library") || lower == "open english" {
            return .openSubject("English")
        }
        if lower.contains("hindi library") || lower == "open hindi" {
            return .openSubject("Hindi")
        }

        if case .chapterWorkspace = context.screenContext {
            if lower.contains("note") { return .switchWorkspaceTab(.notes) }
            if lower.contains("flashcard") { return .switchWorkspaceTab(.flashcards) }
            if lower.contains("mind map") { return .switchWorkspaceTab(.mindMaps) }
        }

        // Explicit topic/study phrase ("Let's study Photosynthesis", "Help me with Electricity", "Study Life Processes", "Open Photosynthesis")
        let studyTopic = stripPrefix(lower, prefixes: [
            "i want to learn about ", "i want to learn ", "let me learn about ", "learn about ", "i want to understand ", "help me understand ",
            "let's study ", "lets study ", "i want to study ", "help me with ", "study ",
            "revise ", "open my ", "open the ", "open ", "select ", "go to ", "show me ", "show "
        ])
        if !studyTopic.isEmpty && studyTopic != lower {
            return .interactiveTopicSession(studyTopic)
        }

        // Direct chapter/topic mention ("Photosynthesis", "Electricity", "Nationalism in India") or active Deep AI Chat follow-up
        let knownTopicKeywords = ["photosynthesis", "life processes", "chemical reaction", "electricity", "linear equation", "quadratic equation", "real number", "nationalism", "resources", "french revolution", "stoma", "chlorophyll"]
        if knownTopicKeywords.contains(where: { lower.contains($0) }) {
            return .interactiveTopicSession(lower)
        }

        if context.isDeepChatActive || context.activeDiscussionTopic != nil {
            return .askFollowUpQuestion(raw)
        }

        return .clarify("Tell me any topic like \"Photosynthesis\", \"Electricity\", or \"Quadratic Equations\" — I'll open it and ask whether you'd like Flashcards, Quiz, Explain It Back, Summary, or AI Deep Chat!")
    }

    // MARK: - String Parsing & Speech-to-Text Tolerance Utilities

    private static func normalizeVoiceArtifacts(_ input: String) -> String {
        var text = input
        let fixes: [(String, String)] = [
            ("photo synthesis", "photosynthesis"),
            ("photosynthesise", "photosynthesis"),
            ("explain it bag", "explain it back"),
            ("explain in back", "explain it back"),
            ("flash card", "flashcard"),
            ("mindmap", "mind map"),
            ("life process ", "life processes "),
            ("quadratic equation ", "quadratic equations "),
            ("linear equation ", "linear equations "),
            ("ai chat", "ai deep chat"),
            ("summarise", "summarize")
        ]
        for (bad, good) in fixes {
            text = text.replacingOccurrences(of: bad, with: good)
        }
        return text
    }

    private static func containsAny(_ text: String, _ phrases: [String]) -> Bool {
        phrases.contains { text.contains($0) }
    }

    private static func stripPrefix(_ raw: String, prefixes: [String]) -> String {
        for p in prefixes where raw.hasPrefix(p) {
            return String(raw.dropFirst(p.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractTargetAfter(_ lower: String, markers: [String]) -> String? {
        for m in markers {
            if let range = lower.range(of: m) {
                let tail = String(lower[range.upperBound...])
                    .replacingOccurrences(of: "please", with: "")
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
                if !tail.isEmpty { return tail }
            }
        }
        return nil
    }

    private static func extractNumber(in text: String, requiresKeyword: String) -> Int? {
        guard text.contains(requiresKeyword) else { return nil }
        return extractAnyInteger(from: text)
    }

    private static func extractAnyInteger(from text: String) -> Int? {
        let words: [String: Int] = [
            "one": 1, "first": 1, "two": 2, "second": 2, "three": 3, "third": 3,
            "four": 4, "fourth": 4, "five": 5, "fifth": 5, "six": 6, "seven": 7,
            "eight": 8, "nine": 9, "ten": 10, "twelve": 12, "fifteen": 15, "twenty": 20
        ]
        for token in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let s = String(token)
            if let n = Int(s) { return n }
            if let mapped = words[s] { return mapped }
        }
        return nil
    }

    private static func extractQuizOptionIndex(_ lower: String) -> Int? {
        let checks: [([String], Int)] = [
            (["option a", "answer a", "choose a", "pick a", "option 1", "option one", "first option"], 0),
            (["option b", "answer b", "choose b", "pick b", "option 2", "option two", "second option"], 1),
            (["option c", "answer c", "choose c", "pick c", "option 3", "option three", "third option"], 2),
            (["option d", "answer d", "choose d", "pick d", "option 4", "option four", "fourth option"], 3)
        ]
        for (patterns, idx) in checks where patterns.contains(where: { lower.contains($0) }) {
            return idx
        }
        if lower == "a" { return 0 }
        if lower == "b" { return 1 }
        if lower == "c" { return 2 }
        if lower == "d" { return 3 }
        return nil
    }
}
