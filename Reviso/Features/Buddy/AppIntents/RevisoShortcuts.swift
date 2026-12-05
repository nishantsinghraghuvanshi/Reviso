import AppIntents
import Foundation

extension Notification.Name {
    static let revisoSiriNavigation = Notification.Name("reviso.siri.navigation")
}

enum SiriNavigationTarget: String {
    case home
    case library
    case practiceFlashcards
    case practiceQuiz
    case explainItBack
}

// MARK: - Siri & Apple Intelligence App Intents

@available(iOS 16.0, *)
struct CheckDueReviewsIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Due Reviews"
    static var description = IntentDescription("Check how many flashcards are scheduled for spaced-repetition review today in Reviso.")

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.sharedSnapshot()
        let dueToday = store.dueFlashcardCount(on: Date())
        let totalCards = store.activeSubjects.flatMap { store.books(for: $0) }.flatMap(\.chapters).reduce(0) { $0 + store.flashcards(forChapter: $1.id).count }
        let topicsCount = store.topicsRevisedCount

        let speech: String
        if dueToday > 0 {
            speech = "You have \(dueToday) flashcard\(dueToday == 1 ? "" : "s") due today in Reviso across \(totalCards) saved cards."
        } else if totalCards > 0 {
            speech = "You're all caught up today! You have \(totalCards) saved flashcards and \(topicsCount) revised topics in Reviso."
        } else {
            speech = "You have no flashcards due yet. Open Reviso Library to import material and create flashcards from it."
        }
        return .result(dialog: IntentDialog(stringLiteral: speech))
    }
}

@available(iOS 16.0, *)
struct OpenLibraryIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Study Library"
    static var description = IntentDescription("Open Reviso Library to view subjects, import PDFs, or generate flashcards.")
    static var openAppWhenRun: Bool = true

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AppStore.queueSiriAction(.library)
        return .result(dialog: "Opening your Reviso Library.")
    }
}

@available(iOS 16.0, *)
struct StartFlashcardsPracticeIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Flashcards Practice"
    static var description = IntentDescription("Launch spaced-repetition flashcard practice in Reviso.")
    static var openAppWhenRun: Bool = true

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AppStore.queueSiriAction(.practiceFlashcards)
        return .result(dialog: "Starting your flashcard practice session in Reviso.")
    }
}

@available(iOS 16.0, *)
struct AskRevisoStudyAssistantIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Reviso Study Assistant"
    static var description = IntentDescription("Find explanations and summaries in your imported Reviso study notes.")

    @Parameter(title: "Topic or Question", requestValueDialog: "What topic or question would you like Reviso to explain?")
    var question: String

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let store = AppStore.sharedSnapshot()
        let notesSnippet = store.savedNotes
            .map { "\($0.title): \($0.extractedText)" }
            .joined(separator: "\n")
        let response = await AppleIntelligenceService.answerStudyQuestion(
            question: question,
            chapterTitle: store.activeSubjects.first?.name ?? store.studentClass.fullLabel,
            notesContext: notesSnippet
        )
        return .result(
            value: response.answer,
            dialog: IntentDialog(stringLiteral: response.answer)
        )
    }
}

@available(iOS 16.0, *)
struct RevisoAppShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .purple }

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckDueReviewsIntent(),
            phrases: [
                "Check my due cards in \(.applicationName)",
                "How many flashcards are due in \(.applicationName)",
                "Check my revision schedule in \(.applicationName)"
            ],
            shortTitle: "Due Reviews",
            systemImageName: "calendar.badge.clock"
        )
        AppShortcut(
            intent: StartFlashcardsPracticeIntent(),
            phrases: [
                "Start flashcards in \(.applicationName)",
                "Practice flashcards in \(.applicationName)",
                "Review my cards in \(.applicationName)"
            ],
            shortTitle: "Practice Flashcards",
            systemImageName: "rectangle.stack.fill"
        )
        AppShortcut(
            intent: OpenLibraryIntent(),
            phrases: [
                "Open Library in \(.applicationName)",
                "Import notes in \(.applicationName)"
            ],
            shortTitle: "Open Library",
            systemImageName: "books.vertical.fill"
        )
        AppShortcut(
            intent: AskRevisoStudyAssistantIntent(),
            phrases: [
                "Ask \(.applicationName) to explain a topic",
                "Summarize my notes in \(.applicationName)"
            ],
            shortTitle: "Ask Reviso AI",
            systemImageName: "sparkles"
        )
    }
}
