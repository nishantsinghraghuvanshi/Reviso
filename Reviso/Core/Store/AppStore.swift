import Foundation
import Observation
import SwiftUI

@Observable
final class AppStore {
    enum Keys {
        static let accounts = "reviso.v3.accounts"
        static let currentEmail = "reviso.v3.currentEmail"
        static let isSignedIn = "reviso.v3.isSignedIn"
        static let hasOnboarded = "reviso.v3.hasOnboarded"
        static let isDarkMode = "reviso.v3.isDarkMode"
        static let remindersEnabled = "reviso.v3.remindersEnabled"
        static let reminderTimestamp = "reviso.v3.reminderTimestamp"
        static let notes = "reviso.v3.notes"
        static let flashcards = "reviso.v3.flashcards"
        static let mindMaps = "reviso.v3.mindMaps"
        static let quizzes = "reviso.v3.quizzes"
        static let studiedTopics = "reviso.v3.studiedTopics"
        static let topicSchedules = "reviso.v3.topicSchedules"
        static let weeklyMinutes = "reviso.v3.weeklyMinutes"
        static let reviewLogs = "reviso.v3.reviewLogs"
        static let pendingSiriTarget = "reviso.v3.pendingSiriTarget"
    }

    static weak var activeInstance: AppStore?

    static func sharedSnapshot() -> AppStore {
        activeInstance ?? AppStore()
    }

    static func queueSiriAction(_ target: SiriNavigationTarget) {
        UserDefaults.standard.set(target.rawValue, forKey: Keys.pendingSiriTarget)
        DispatchQueue.main.async {
            if let live = activeInstance {
                live.handleSiriNavigation(target)
                UserDefaults.standard.removeObject(forKey: Keys.pendingSiriTarget)
            } else {
                NotificationCenter.default.post(name: .revisoSiriNavigation, object: target.rawValue)
            }
        }
    }

    var accounts: [RegisteredAccount] {
        didSet { saveJSON(accounts, forKey: Keys.accounts) }
    }

    var currentEmail: String? {
        didSet { UserDefaults.standard.set(currentEmail, forKey: Keys.currentEmail) }
    }

    var isSignedIn: Bool {
        didSet { UserDefaults.standard.set(isSignedIn, forKey: Keys.isSignedIn) }
    }

    var hasOnboarded: Bool {
        didSet { UserDefaults.standard.set(hasOnboarded, forKey: Keys.hasOnboarded) }
    }

    var fullName: String = ""
    var studentClass: StudentClass = .class10
    var selectedStream: AcademicStream? = nil
    var selectedSubjectIDs: Set<String> = []
    var mathCourseTier: MathCourseTier? = nil
    var selectedAvatar: StudentAvatar = .purple
    var customPhotoData: Data? = nil

    var isDarkMode: Bool {
        didSet { UserDefaults.standard.set(isDarkMode, forKey: Keys.isDarkMode) }
    }

    var remindersEnabled: Bool {
        didSet {
            UserDefaults.standard.set(remindersEnabled, forKey: Keys.remindersEnabled)
            if hasOnboarded { ReminderScheduler.refresh(enabled: remindersEnabled, time: reminderTime) }
        }
    }

    var reminderTime: Date {
        didSet {
            UserDefaults.standard.set(reminderTime.timeIntervalSince1970, forKey: Keys.reminderTimestamp)
            if hasOnboarded { ReminderScheduler.refresh(enabled: remindersEnabled, time: reminderTime) }
        }
    }

    // Per-chapter persisted library & study state (starts empty on fresh onboarding!)
    var savedNotes: [StudyNoteDocument] {
        didSet { saveJSON(savedNotes, forKey: Keys.notes) }
    }

    var savedFlashcards: [FlashcardItem] {
        didSet { saveJSON(savedFlashcards, forKey: Keys.flashcards) }
    }

    var savedMindMaps: [MindMapDocument] {
        didSet { saveJSON(savedMindMaps, forKey: Keys.mindMaps) }
    }

    var savedQuizzes: [QuizQuestionItem] {
        didSet { saveJSON(savedQuizzes, forKey: Keys.quizzes) }
    }

    var studiedTopics: [StudiedTopicRecord] {
        didSet { saveJSON(studiedTopics, forKey: Keys.studiedTopics) }
    }

    var topicSchedules: [TopicScheduleItem] {
        didSet { saveJSON(topicSchedules, forKey: Keys.topicSchedules) }
    }

    var reviewLogs: [ReviewLog] {
        didSet { saveJSON(reviewLogs, forKey: Keys.reviewLogs) }
    }

    var weeklyMinutes: [DayRevisionPoint] {
        didSet { saveJSON(weeklyMinutes, forKey: Keys.weeklyMinutes) }
    }

    var selectedTab: MainTab = .home
    /// True while a full-screen picker is open, so the shell can dim the top bar too.
    var isPickerOverlayShown = false
    var libraryRootNonce = UUID()

    // Voice Navigation Routing State (non-persisted runtime deep links)
    var voiceTargetSubjectID: String? = nil
    var voiceTargetBook: BookItem? = nil
    var voiceTargetChapter: ChapterItem? = nil
    var voiceTargetWorkspaceTab: ChapterWorkspaceTab? = nil
    var voiceSelectedTopicID: String? = nil
    var voiceSelectedTopicTitle: String? = nil
    var voiceNavigationNonce = UUID()
    var voiceBackNonce = UUID()
    var voiceProfileNonce = UUID()
    var voicePracticeLaunchNonce = UUID()
    var voicePracticeFormat: PracticeFormat? = nil
    var voicePracticeSubjectID: String? = nil
    var voicePracticeChapterID: String? = nil
    var voicePracticeTopicQuery: String? = nil
    /// Set by Home's "Study next topic"; Practice applies it to its filters once and clears it.
    var practicePreselection: TopicScheduleItem? = nil
    var voicePracticeQuestionCount: Int = 5
    var voicePracticeOralQuiz: Bool = false
    var voicePracticeHarderQuiz: Bool = false

    init() {
        let defaults = UserDefaults.standard

        self.accounts = Self.loadJSON([RegisteredAccount].self, forKey: Keys.accounts) ?? []

        let savedEmail = defaults.string(forKey: Keys.currentEmail)
        let signedIn = defaults.bool(forKey: Keys.isSignedIn) && savedEmail != nil
        self.currentEmail = savedEmail
        self.isSignedIn = signedIn
        self.hasOnboarded = defaults.bool(forKey: Keys.hasOnboarded) && signedIn

        self.isDarkMode = defaults.bool(forKey: Keys.isDarkMode)
        self.remindersEnabled = defaults.object(forKey: Keys.remindersEnabled) as? Bool ?? true

        if let ts = defaults.object(forKey: Keys.reminderTimestamp) as? Double {
            self.reminderTime = Date(timeIntervalSince1970: ts)
        } else {
            var comps = DateComponents()
            comps.hour = 19
            comps.minute = 30
            self.reminderTime = Calendar.current.date(from: comps) ?? Date()
        }

        self.savedNotes = Self.loadJSON([StudyNoteDocument].self, forKey: Keys.notes) ?? []
        self.savedFlashcards = Self.loadJSON([FlashcardItem].self, forKey: Keys.flashcards) ?? []
        self.savedMindMaps = Self.loadJSON([MindMapDocument].self, forKey: Keys.mindMaps) ?? []
        self.savedQuizzes = Self.loadJSON([QuizQuestionItem].self, forKey: Keys.quizzes) ?? []
        self.studiedTopics = Self.loadJSON([StudiedTopicRecord].self, forKey: Keys.studiedTopics) ?? []
        self.topicSchedules = Self.loadJSON([TopicScheduleItem].self, forKey: Keys.topicSchedules) ?? []
        self.weeklyMinutes = Self.loadJSON([DayRevisionPoint].self, forKey: Keys.weeklyMinutes) ?? Self.emptyWeek()
        self.reviewLogs = Self.loadJSON([ReviewLog].self, forKey: Keys.reviewLogs) ?? []

        Self.activeInstance = self

        if let email = savedEmail,
           let active = accounts.first(where: { $0.email.caseInsensitiveCompare(email) == .orderedSame }) {
            loadProfile(from: active)
        }
        upgradeStudyActivities()
        syncTopicSchedules()
        rollWeeklyMinutesIfNeeded()
    }

    /// Retain review history while replacing the earlier fragment-based generated activities.
    private func upgradeStudyActivities() {
        let chapters = SubjectCatalogue.allAvailableSubjects(for: studentClass, stream: selectedStream)
            .flatMap { books(for: $0) }.flatMap(\.chapters)
        for note in savedNotes where UploadedStudyContent.isReadable(note.extractedText) {
            guard let chapter = chapters.first(where: { $0.id == note.chapterID }) else { continue }
            let legacy = savedFlashcards.filter { $0.sourceDocumentID == note.id && $0.generationVersion == nil
                && ($0.question.hasPrefix("Explain this point from your uploaded material:") || $0.question.hasPrefix("Explain this source point:")) }
            if !legacy.isEmpty {
                let fresh = UploadedStudyContent.flashcards(chapter: chapter, text: note.extractedText, count: max(12, legacy.count))
                let legacyIDs = Set(legacy.map(\.id))
                for index in savedFlashcards.indices where legacyIDs.contains(savedFlashcards[index].id) { savedFlashcards[index].generationVersion = 0 }
                var reused = Set<UUID>()
                for card in fresh {
                    if let previous = legacy.first(where: { !reused.contains($0.id) &&
                        (StudyTextNormalizer.supports(card.answer, in: StudyTextNormalizer.clean($0.answer)) || StudyTextNormalizer.supports($0.answer, in: card.answer)) }),
                       let index = savedFlashcards.firstIndex(where: { $0.id == previous.id }) {
                        var updated = FlashcardItem(id: previous.id, chapterID: chapter.id, topicTitle: card.topicTitle,
                            question: card.question, answer: card.answer, keyPoints: card.keyPoints, tintIndex: previous.tintIndex,
                            isBookmarked: previous.isBookmarked, sourceDocumentID: note.id, generationVersion: 2,
                            stabilityDays: previous.stabilityDays, easeFactor: previous.easeFactor, repetitions: previous.repetitions,
                            lapses: previous.lapses, lastReviewedAt: previous.lastReviewedAt, nextReviewAt: previous.nextReviewAt, lastRating: previous.lastRating)
                        updated.generationVersion = 2
                        savedFlashcards[index] = updated
                        reused.insert(previous.id)
                    } else { appendGeneratedFlashcards([card], sourceDocumentID: note.id) }
                }
            }
            let oldQuestions = savedQuizzes.filter { $0.sourceDocumentID == note.id && $0.generationVersion == nil
                && $0.question.hasPrefix("Complete the quotation from your uploaded material:") }
            if !oldQuestions.isEmpty {
                let oldIDs = Set(oldQuestions.map(\.id))
                for index in savedQuizzes.indices where oldIDs.contains(savedQuizzes[index].id) { savedQuizzes[index].generationVersion = 0 }
                savedQuizzes += UploadedStudyContent.quiz(chapter: chapter, text: note.extractedText, count: max(8, oldQuestions.count)).map {
                    var question = $0; question.sourceDocumentID = note.id; return question
                }
            }
            for index in savedMindMaps.indices where savedMindMaps[index].sourceDocumentID == note.id && savedMindMaps[index].generationVersion == nil {
                if savedMindMaps[index].fullRootNode.allNodes.contains(where: { $0.groupingRationale.contains("Added by the student") }) { continue }
                guard let fresh = try? IntelligentMindMapService.localMap(for: chapter, sourceTitle: note.title, text: note.extractedText) else { continue }
                var map = savedMindMaps[index]
                let exclusions = Set(map.branches.filter { !$0.isIncluded }.map { MindMapDocumentUnderstanding.key($0.title) })
                map.replaceRoot(fresh.fullRootNode)
                for branch in map.branches.indices { map.branches[branch].isIncluded = !exclusions.contains(MindMapDocumentUnderstanding.key(map.branches[branch].title)) }
                map.title = fresh.title; map.generationNotes = fresh.generationNotes; map.generationVersion = 2
                savedMindMaps[index] = map
            }
        }
        for index in savedFlashcards.indices where savedFlashcards[index].generationVersion != 0
            && savedFlashcards[index].nextReviewAt == nil && savedFlashcards[index].lastReviewedAt == nil {
            savedFlashcards[index].nextReviewAt = Date()
        }
    }

    static func emptyWeek() -> [DayRevisionPoint] {
        ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map {
            DayRevisionPoint(id: $0, dayLabel: $0, minutes: 0)
        }
    }



    /// Whether a note has readable text. Checking means scanning the whole note, so the answer is remembered per note
    /// (and re-checked if its text changes length). Home asks this dozens of times per refresh.
    @ObservationIgnored var readableCache: [UUID: (length: Int, readable: Bool)] = [:]

    // MARK: - Persistence Helpers

    func resetStudyData() {
        savedNotes = []
        savedFlashcards = []
        savedMindMaps = []
        savedQuizzes = []
        studiedTopics = []
        topicSchedules = []
        reviewLogs = []
        weeklyMinutes = Self.emptyWeek()
    }

    func isValidEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@")
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        return parts[1].contains(".") && !parts[1].hasPrefix(".") && !parts[1].hasSuffix(".")
    }

    func loadProfile(from account: RegisteredAccount) {
        fullName = account.fullName
        studentClass = account.studentClass
        selectedStream = account.selectedStream
        selectedSubjectIDs = Set(account.selectedSubjectIDs)
        mathCourseTier = account.mathCourseTier
        selectedAvatar = account.selectedAvatar
    }

    func syncCurrentAccount(completedSetup: Bool) {
        guard let email = currentEmail,
              let index = accounts.firstIndex(where: { $0.email.caseInsensitiveCompare(email) == .orderedSame }) else {
            return
        }
        accounts[index].fullName = fullName
        accounts[index].studentClass = studentClass
        accounts[index].selectedStream = selectedStream
        accounts[index].selectedSubjectIDs = Array(selectedSubjectIDs)
        accounts[index].mathCourseTier = mathCourseTier
        accounts[index].selectedAvatar = selectedAvatar
        accounts[index].hasCompletedSetup = completedSetup
    }

    func saveJSON<T: Encodable>(_ value: T, forKey key: String) {
        if let encoded = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(encoded, forKey: key)
        }
    }

    static func loadJSON<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
