// xcode: set sdk=iOS

import SwiftUI

struct PracticeView: View {
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    @State private var selectedFormat: PracticeFormat = .flashcards
    @State private var selectedSubjectID: String?
    @State private var selectedChapterIDs: Set<String> = []
    @State private var selectedTopicIDs: Set<String> = []

    @State private var userChoseFormat = false
    @State private var showSubjectPicker = false
    @State private var showChapterPicker = false
    @State private var showTopicPicker = false

    @State private var activeSession: PracticeLaunchDestination?
    @State private var generationError: String?

    private var activeSubject: SubjectItem? {
        if let id = selectedSubjectID, let found = store.activeSubjects.first(where: { $0.id == id }) {
            return found
        }
        return store.activeSubjects.first
    }

    private var availableChapters: [ChapterItem] {
        guard let subject = activeSubject else { return [] }
        return store.books(for: subject).flatMap(\.chapters)
    }

    private var effectiveChapters: [ChapterItem] {
        let filtered = availableChapters.filter { selectedChapterIDs.contains($0.id) }
        return filtered.isEmpty ? availableChapters.filter { store.hasImportedMaterial(forChapter: $0.id) } : filtered
    }

    /// Only recommended once chapters are chosen, and only from practice done on those chapters.
    private var recommendedFormat: PracticeFormat? {
        let chosen = availableChapters.filter { selectedChapterIDs.contains($0.id) }
        guard !chosen.isEmpty else { return nil }
        return store.recommendedPracticeFormat(forChapterIDs: Set(chosen.map(\.id)))
    }

    private var primaryChapter: ChapterItem? {
        effectiveChapters.first
    }

    private var chapterLabel: String {
        if selectedChapterIDs.isEmpty {
            return "Choose chapters"
        }
        if selectedChapterIDs.count == 1, let first = effectiveChapters.first {
            return first.title
        }
        return "\(selectedChapterIDs.count) chapters"
    }

    private var topicLabel: String {
        if selectedTopicIDs.isEmpty {
            return "All Topics"
        }
        return selectedTopicIDs.count == 1 ? "1 topic" : "\(selectedTopicIDs.count) topics"
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let isCompact = proxy.size.width < 880
                let horizontalPad: CGFloat = AppSpacing.screenMargin(isCompact: isCompact)
                let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Practice")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Text("What do you want to practice?")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundStyle(Color.appBody)
                        }
                        .padding(.top, 10)

                        // Format Selector Cards (Flashcards / Quiz / Explain it).
                        // Mind maps are opened from the Library, so they are not offered here.
                        LazyVGrid(
                            columns: isCompact
                                ? [GridItem(.adaptive(minimum: 220, maximum: 360), spacing: 16)]
                                : Array(repeating: GridItem(.flexible(), spacing: 16), count: 3),
                            alignment: .leading,
                            spacing: 16
                        ) {
                            ForEach(PracticeFormat.allCases.filter { $0 != .mindMap }) { format in
                                formatCard(format)
                            }
                        }

                        methodHint

                        if primaryChapter == nil || !effectiveChapters.allSatisfy({ store.hasImportedMaterial(forChapter: $0.id) }) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(UploadedStudyContent.importMessage).font(.system(size: 14)).foregroundStyle(Color.appSecondaryText)
                                Button("Import material in Library") { store.openLibraryRoot() }.buttonStyle(.bordered)
                            }
                        }

                        // Filter Pill Bar (Subject / Chapter / Topic / Primary Action)
                        Group {
                            if isCompact {
                                VStack(spacing: 12) {
                                    HStack(spacing: 10) {
                                        filterPill(title: "Subject", value: activeSubject?.name ?? "Choose subject") {
                                            showSubjectPicker = true
                                        }
                                        filterPill(title: "Chapter", value: chapterLabel) {
                                            showChapterPicker = true
                                        }
                                    }
                                    HStack(spacing: 10) {
                                        filterPill(title: "Topic", value: topicLabel) {
                                            showTopicPicker = true
                                        }
                                        launchButton
                                    }
                                }
                            } else {
                                HStack(spacing: 14) {
                                    filterPill(title: "Subject", value: activeSubject?.name ?? "Choose subject") {
                                        showSubjectPicker = true
                                    }
                                    filterPill(title: "Chapter", value: chapterLabel) {
                                        showChapterPicker = true
                                    }
                                    filterPill(title: "Topic", value: topicLabel) {
                                        showTopicPicker = true
                                    }
                                    launchButton
                                }
                            }
                        }
                        .padding(16)
                        .surfaceCard(20)
                    }
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                }
            }

            if showSubjectPicker {
                ChooseSubjectOverlay(
                    subjects: store.activeSubjects,
                    selectedID: activeSubject?.id,
                    onSelect: { subject in
                        selectedSubjectID = subject.id
                        selectedChapterIDs.removeAll()
                        selectedTopicIDs.removeAll()
                        showSubjectPicker = false
                    },
                    onDismiss: { showSubjectPicker = false }
                )
                .zIndex(10)
            }

            if showChapterPicker {
                ChooseChaptersOverlay(
                    subjectName: activeSubject?.name ?? "",
                    studentClass: store.studentClass,
                    books: activeSubject.map { store.books(for: $0) } ?? [],
                    selection: $selectedChapterIDs,
                    onApply: {
                        selectedTopicIDs.removeAll()
                        showChapterPicker = false
                    },
                    onDismiss: { showChapterPicker = false }
                )
                .zIndex(11)
            }

            if showTopicPicker {
                ChooseTopicsOverlay(
                    chapters: effectiveChapters,
                    selection: $selectedTopicIDs,
                    onApply: { showTopicPicker = false },
                    onDismiss: { showTopicPicker = false }
                )
                .zIndex(12)
            }
        }
        .alert("Study material needed", isPresented: Binding(get: { generationError != nil }, set: { if !$0 { generationError = nil } })) {
            Button("OK") { generationError = nil }
        } message: { Text(generationError ?? "") }
        .animation(.easeInOut(duration: 0.18), value: showSubjectPicker)
        .animation(.easeInOut(duration: 0.18), value: showChapterPicker)
        .animation(.easeInOut(duration: 0.18), value: showTopicPicker)
        .onChange(of: showSubjectPicker || showChapterPicker || showTopicPicker) { _, shown in
            store.isPickerOverlayShown = shown
        }
        .onDisappear { store.isPickerOverlayShown = false }
        .onChange(of: recommendedFormat, initial: true) { _, rec in
            if !userChoseFormat, let rec { selectedFormat = rec }
        }
        .onChange(of: store.practicePreselection, initial: true) { _, item in
            guard let item else { return }
            store.practicePreselection = nil
            userChoseFormat = false
            selectedSubjectID = item.subjectID
            selectedChapterIDs = [item.chapterID]
            selectedTopicIDs = [item.chapterID + "::" + item.topicTitle]
        }
        .onChange(of: store.voicePracticeLaunchNonce, initial: true) { _, _ in
            if let format = store.voicePracticeFormat {
                store.voicePracticeFormat = nil
                selectedFormat = format
                if let subjID = store.voicePracticeSubjectID {
                    selectedSubjectID = subjID
                }
                if let chapID = store.voicePracticeChapterID {
                    selectedChapterIDs = [chapID]
                } else {
                    selectedChapterIDs.removeAll()
                }
                if activeSession != nil {
                    activeSession = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        startPracticeSession(
                            questionCount: store.voicePracticeQuestionCount,
                            topicQuery: store.voicePracticeTopicQuery,
                            isOral: store.voicePracticeOralQuiz,
                            harder: store.voicePracticeHarderQuiz
                        )
                    }
                } else {
                    startPracticeSession(
                        questionCount: store.voicePracticeQuestionCount,
                        topicQuery: store.voicePracticeTopicQuery,
                        isOral: store.voicePracticeOralQuiz,
                        harder: store.voicePracticeHarderQuiz
                    )
                }
            }
        }
        .onChange(of: activeSession) { _, session in
            if session == nil {
                voice.screenContext = .practiceSetup
            }
        }
        .navigationDestination(item: $activeSession) { destination in
            switch destination {
            case .flashcards(let subject, let chapter, let cards):
                FlashcardPracticeView(
                    subjectName: subject.name,
                    subjectID: subject.id,
                    chapter: chapter,
                    cards: cards
                )
                .navigationBarHidden(true)
            case .quiz(let subject, let chapter, let questions, let isOral):
                QuizPracticeView(
                    subjectName: subject.name,
                    subjectID: subject.id,
                    chapter: chapter,
                    questions: questions,
                    initialOralMode: isOral
                )
                .navigationBarHidden(true)
            case .explainIt(let subject, let chapter, let prompt):
                ExplainItBackView(
                    subjectName: subject.name,
                    subjectID: subject.id,
                    chapter: chapter,
                    prompt: prompt
                )
                .navigationBarHidden(true)
            case .mindMap(let subject, let chapter, let map):
                MindMapWorkspaceView(
                    mindMap: map,
                    subjectName: subject.name,
                    bookDiscipline: subject.name,
                    chapter: chapter,
                    skipReviewScreen: false
                )
                .navigationBarHidden(true)
            }
        }
    }

    private var methodHint: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "info.circle").font(.appLabel(.semibold))
                if let rec = recommendedFormat {
                    Text("Recommended: \(rec.rawValue). It\u{2019}s where you need the most practice on \(selectedChapterIDs.count == 1 ? "this chapter" : "these chapters").")
                        .font(.appBody(.semibold))
                } else {
                    Text("Choose a chapter to see which method to practise first.")
                        .font(.appBody(.semibold))
                }
            }
            .foregroundStyle(Color.appHeading)
            Text("Your readiness counts flashcards, quiz and explain it, so one method on its own won\u{2019}t get you to 100%.")
                .font(.system(size: 13)).foregroundStyle(Color.appBody)
        }
    }

    private func formatCard(_ format: PracticeFormat) -> some View {
        let isSelected = selectedFormat == format
        return Button {
            userChoseFormat = true
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedFormat = format
            }
        } label: {
            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? Color.appPrimary.opacity(0.14) : Color.appPrimaryTint)
                        .frame(width: 44, height: 44)
                    Image(systemName: format.iconName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.appPrimaryDeep)
                }

                Text(format.rawValue)
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(Color.appHeading)

                Text(format.subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.appSecondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 24)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, minHeight: 188)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isSelected ? Color.appPrimaryTint : Color.appSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? Color.appPrimaryDeep : Color.appBorder, lineWidth: isSelected ? 1.8 : 1)
            )
            .overlay(alignment: .topTrailing) {
                if format == recommendedFormat {
                    Text("Recommended")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.appBackground)
                        .padding(.horizontal, 10).frame(height: 22)
                        .background(Capsule().fill(Color.appPrimaryDeep))
                        .padding(10)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func filterPill(title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.appSecondaryText)
                    Text(value)
                        .font(.appBody(.semibold))
                        .foregroundStyle(Color.appHeading)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.appCaption(.semibold))
                    .foregroundStyle(Color.appSecondaryText)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 60)
            .surfaceCard(14)
        }
        .buttonStyle(.plain)
    }

    private var launchButton: some View {
        Button {
            startPracticeSession()
        } label: {
            Text(selectedFormat.actionTitle)
                .font(.appBodyLarge(.bold))
                .foregroundStyle(.white)
                .frame(width: 210, height: 60)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.appPrimaryDeep))
        }
        .buttonStyle(.plain)
        .disabled(activeSubject == nil || primaryChapter == nil || !effectiveChapters.allSatisfy { store.hasImportedMaterial(forChapter: $0.id) })
    }

    private func startPracticeSession(
        questionCount: Int? = nil,
        topicQuery: String? = nil,
        isOral: Bool = false,
        harder: Bool = false
    ) {
        guard let subject = activeSubject, let chapter = primaryChapter,
              effectiveChapters.allSatisfy({ store.hasImportedMaterial(forChapter: $0.id) }) else {
            generationError = UploadedStudyContent.importMessage
            return
        }
        let notes = store.notes(forChapter: chapter.id)
        guard let source = notes.first else { generationError = UploadedStudyContent.importMessage; return }
        do {
            switch selectedFormat {
            case .flashcards:
                let targetCount = questionCount.map { max(4, $0) } ?? 24
                let chosenTopics = effectiveChapters.flatMap { chapter in
                    selectedTopicIDs.compactMap { id -> String? in
                        let prefix = chapter.id + "::"
                        return id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : nil
                    }
                }
                let cards = store.prepareFlashcardDeck(chapters: effectiveChapters, topics: chosenTopics, topicQuery: topicQuery, count: targetCount)
                guard !cards.isEmpty else { throw UploadedStudyError.insufficientContent }
                activeSession = .flashcards(subject: subject, chapter: chapter, cards: cards)
            case .quiz:
                let targetCount = questionCount.map { max(1, $0) } ?? 10
                var questions: [QuizQuestionItem] = []
                for selectedChapter in effectiveChapters where questions.count < targetCount {
                    questions += LearningService.generateQuizQuestions(
                        chapter: selectedChapter,
                        topicQuery: topicQuery,
                        count: targetCount - questions.count,
                        harder: harder,
                        store: store
                    )
                }
                guard !questions.isEmpty else { throw UploadedStudyError.insufficientContent }
                activeSession = .quiz(subject: subject, chapter: chapter, questions: questions, isOral: isOral)
            case .explainIt:
                let combined = store.combinedNotesText(forChapter: chapter.id)
                let prompt = try UploadedStudyContent.explainPrompt(
                    chapter: chapter,
                    text: combined.isEmpty ? source.extractedText : combined,
                    sourceID: source.id,
                    topicQuery: topicQuery
                )
                activeSession = .explainIt(subject: subject, chapter: chapter, prompt: prompt)
            case .mindMap:
                let combined = store.combinedNotesText(forChapter: chapter.id)
                var map = try IntelligentMindMapService.localMap(
                    for: chapter,
                    sourceTitle: source.title,
                    text: combined.isEmpty ? source.extractedText : combined
                )
                map.sourceDocumentID = source.id
                // Reopen the map already saved for this upload instead of adding another copy on every launch.
                if let saved = store.savedMindMaps.first(where: { $0.chapterID == chapter.id && $0.sourceDocumentID == source.id }) {
                    map = saved
                } else {
                    store.saveMindMap(map)
                }
                activeSession = .mindMap(subject: subject, chapter: chapter, map: map)
            }
        } catch { generationError = error.localizedDescription }

    }
}

// MARK: - Overlay · Choose Subject (4:4622)

// MARK: - Overlay · Choose Chapters (Multi-select) (4:4662)

// MARK: - Overlay · Choose Topics (Multi-select) (4:4707)

