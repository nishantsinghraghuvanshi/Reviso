// xcode: set sdk=iOS

import SwiftUI

struct FlashcardPracticeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    let subjectName: String
    let subjectID: String
    let chapter: ChapterItem
    let cards: [FlashcardItem]
    /// Talking practice started from Buddy on Home: asks each question aloud, listens, and rates from the answer.
    var narrative: Bool = false

    @State private var queue: [FlashcardItem] = []
    @State private var isFlipped = false
    @State private var reviewedCount = 0
    @State private var ratingCounts: [ReviewRating: Int] = [.again: 0, .hard: 0, .good: 0, .easy: 0]
    @State private var sessionComplete = false
    @State private var bookmarkedIDs: Set<UUID> = []
    @State private var lastEvaluation: FlashcardAnswerEvaluation? = nil
    @State private var autoAdvanceTask: Task<Void, Never>? = nil
    @State private var clock = SessionClock()

    private var totalInitialCards: Int {
        max(cards.count, 1)
    }

    private var currentCard: FlashcardItem? {
        queue.first
    }

    private var progressFraction: Double {
        if sessionComplete { return 1.0 }
        // Cards rated "Again" are re-queued, so the reviewed count can reach the deck size
        // while a card is still showing; clamp so the bar never overflows its track.
        let completed = min(reviewedCount, totalInitialCards)
        let fraction = Double(max(1, completed + 1)) / Double(max(totalInitialCards, 1))
        return min(fraction, 1.0)
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            if sessionComplete {
                sessionCompleteView
            } else if let card = currentCard {
                activeCardView(card: card)
            }
        }
        .onAppear {
            startFreshQueue()
            syncVoiceContext()
            if narrative || voice.voiceGuidedSession || voice.isHUDExpanded {
                voice.voiceGuidedSession = false
                voice.isContinuousMode = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    narrateCurrentFrontCard(isFirst: true)
                }
            }
        }
        .buddyVoiceBar(active: voice.isHUDExpanded || voice.isContinuousMode)
        .onDisappear {
            autoAdvanceTask?.cancel()
            voice.stopListening()
            voice.stopSpeaking()
            voice.isContinuousMode = false
        }
        .onChange(of: isFlipped) { _, _ in clock.touch(); syncVoiceContext() }
        .onChange(of: sessionComplete) { _, _ in syncVoiceContext() }
        .onChange(of: voice.latestCommand) { _, envelope in
            guard let envelope else { return }
            switch envelope.action {
            case .readCard:
                if let card = currentCard {
                    if isFlipped {
                        let pts = card.keyPoints.isEmpty ? "" : " Key exam points: \(card.keyPoints.joined(separator: ". "))."
                        voice.speak("\(card.answer).\(pts)")
                    } else {
                        narrateCurrentFrontCard(isFirst: false)
                    }
                }
            case .flipCard(let toBack):
                withAnimation(.spring(duration: 0.35)) {
                    isFlipped = toBack ?? !isFlipped
                }
                if isFlipped, let card = currentCard {
                    let pts = card.keyPoints.isEmpty ? "" : " Key points: \(card.keyPoints.joined(separator: ". "))."
                    voice.speak("\(card.answer).\(pts) Say Again, Hard, Good, or Easy to rate your recall.")
                }
            case .evaluateFlashcardSpokenAnswer(let spoken):
                if let card = currentCard {
                    autoAdvanceTask?.cancel()
                    let eval = LearningService.evaluateSpokenFlashcardAnswer(spoken: spoken, card: card)
                    lastEvaluation = eval
                    withAnimation(.spring(duration: 0.35)) {
                        isFlipped = true
                    }
                    voice.conversationHistory.append(
                        StudyBuddyChatMessage(
                            isStudent: false,
                            text: eval.spokenFeedback,
                            executedActions: [eval.verdict.badgeTitle]
                        )
                    )
                    voice.speak(eval.spokenFeedback, resumeAfter: false)
                    let targetCard = card
                    let targetRating = eval.verdict.suggestedRating
                    autoAdvanceTask = Task { @MainActor in
                        // Wait for Buddy to finish speaking the evaluation, then auto-rate & advance to next card.
                        while voice.isSpeaking && !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(200))
                        }
                        try? await Task.sleep(for: .milliseconds(900))
                        guard !Task.isCancelled, currentCard?.id == targetCard.id, !sessionComplete else { return }
                        rateCurrentCard(card: targetCard, rating: targetRating, narrateNext: true, source: .spokenAuto)
                    }
                }
            case .rateCard(let rating):
                if let card = currentCard {
                    autoAdvanceTask?.cancel()
                    rateCurrentCard(card: card, rating: rating, narrateNext: true)
                }
            case .bookmarkCard:
                if let card = currentCard {
                    if bookmarkedIDs.contains(card.id) {
                        bookmarkedIDs.remove(card.id)
                    } else {
                        bookmarkedIDs.insert(card.id)
                    }
                }
            case .restartFlashcards:
                autoAdvanceTask?.cancel()
                lastEvaluation = nil
                startFreshQueue()
                syncVoiceContext()
                narrateCurrentFrontCard(isFirst: true)
            case .closeSession:
                autoAdvanceTask?.cancel()
                dismiss()
            default:
                break
            }
        }
    }

    private func narrateCurrentFrontCard(isFirst: Bool) {
        guard let card = currentCard, !sessionComplete else { return }
        let intro = isFirst
            ? "Card 1 of \(totalInitialCards) on \(chapter.title). \(card.question)"
            : "Card \(min(reviewedCount + 1, totalInitialCards)) of \(totalInitialCards). \(card.question)"
        voice.speak(intro, resumeAfter: true)
    }

    private func syncVoiceContext() {
        voice.screenContext = .flashcards(
            chapterTitle: chapter.title,
            isFlipped: isFlipped,
            sessionComplete: sessionComplete
        )
    }

    private func startFreshQueue() {
        queue = cards
        isFlipped = false
        reviewedCount = 0
        ratingCounts = [.again: 0, .hard: 0, .good: 0, .easy: 0]
        sessionComplete = queue.isEmpty
    }

    private func activeCardView(card: FlashcardItem) -> some View {
        GeometryReader { proxy in
            let horizontalPad: CGFloat = proxy.size.width < 820 ? 20 : 36
            let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

            VStack(alignment: .leading, spacing: 18) {
                RevisoBackButton(label: isFlipped ? "Flip back to question" : "Back to practice") {
                    if isFlipped {
                        withAnimation(.spring(duration: 0.35)) { isFlipped = false }
                    } else {
                        dismiss()
                    }
                }
                .padding(.top, 24)

                HStack(alignment: .center) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Flashcards")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                        Text("· \(subjectName) · \(chapter.title)")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.appSecondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Text("Card \(min(reviewedCount + 1, totalInitialCards)) of \(totalInitialCards)")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.appPrimaryTint))
                }

                // Progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.appPrimaryTint)
                            .frame(height: 6)
                        Capsule()
                            .fill(Color.appPrimaryDeep)
                            .frame(width: geo.size.width * progressFraction, height: 6)
                    }
                }
                .frame(height: 6)

                Spacer(minLength: 10)

                // Interactive Flashcard
                Button {
                    withAnimation(.spring(duration: 0.35)) {
                        isFlipped.toggle()
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.appSurface)
                            .shadow(color: Color(red: 0.15, green: 0.1, blue: 0.3).opacity(0.05), radius: 14, x: 0, y: 6)
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.appBorder, lineWidth: 1)

                        if !isFlipped {
                            frontCardContent(card: card)
                        } else {
                            backCardContent(card: card)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 380, maxHeight: 450)
                }
                .buttonStyle(.plain)

                if isFlipped {
                    VStack(spacing: 12) {
                        Text("How well did you recall this? Tap a rating to advance")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.appHeading)

                        HStack(spacing: 14) {
                            ForEach(ReviewRating.allCases) { rating in
                                let interval = SpacedRepetitionEngine.previewInterval(for: card, rating: rating)
                                Button {
                                    rateCurrentCard(card: card, rating: rating)
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(rating.displayName)
                                            .font(.appBodyLarge(.bold))
                                            .foregroundStyle(rating.accentColor)
                                        Text(interval.label)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(rating.accentColor.opacity(0.85))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 68)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(rating.tintColor))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(rating.accentColor.opacity(0.35), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 8)
                }

                Spacer(minLength: 16)
            }
            .frame(width: contentWidth)
            .frame(maxWidth: .infinity)
        }
    }

    private func finishButton(_ title: String, systemImage: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 14.5, weight: prominent ? .bold : .semibold))
                .foregroundStyle(prominent ? Color.white : Color.appPrimaryDeep)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(prominent ? Color.appPrimaryDeep : Color.appSurface))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.appBorder, lineWidth: prominent ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    /// When the cards from this session come back, from the schedule they were just given.
    private var nextReviewSummary: String {
        let ids = Set(cards.map(\.id))
        let upcoming = store.savedFlashcards.filter { ids.contains($0.id) }.compactMap(\.nextReviewAt).filter { $0 > Date() }.min()
        guard let upcoming else { return "Spaced repetition schedule updated" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Next review \(formatter.localizedString(for: upcoming, relativeTo: Date()))"
    }

    private func frontCardContent(card: FlashcardItem) -> some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    if bookmarkedIDs.contains(card.id) {
                        bookmarkedIDs.remove(card.id)
                    } else {
                        bookmarkedIDs.insert(card.id)
                    }
                } label: {
                    Image(systemName: bookmarkedIDs.contains(card.id) ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.appPrimaryDeep)
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.appBackground))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.appBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Text(card.question)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.appHeading)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()

            Divider().overlay(Color.appBorder)

            HStack(spacing: 6) {
                Image(systemName: "arrow.uturn.left")
                    .font(.appCaption(.semibold))
                Text("Tap anywhere to flip")
                    .font(.appLabel(.semibold))
            }
            .foregroundStyle(Color.appPrimaryDeep)
            .padding(.horizontal, 18)
            .frame(height: 36)
            .background(Capsule().fill(Color.appPrimaryTint))
            .padding(.top, 12)
        }
        .padding(24)
    }

    private func backCardContent(card: FlashcardItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let eval = lastEvaluation {
                let style: (bg: Color, fg: Color, icon: String) = {
                    switch eval.verdict {
                    case .correct(let isStrong):
                        return (Color("RatingEasyTint"), Color("RatingEasy"), isStrong ? "checkmark.seal.fill" : "checkmark.circle.fill")
                    case .lags:
                        return (Color("RatingHardTint"), Color("RatingHard"), "exclamationmark.circle.fill")
                    case .incorrect:
                        return (Color("RatingAgainTint"), Color.appDestructive, "xmark.circle.fill")
                    }
                }()

                HStack(spacing: 10) {
                    Image(systemName: style.icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(style.fg)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(eval.verdict.badgeTitle)
                            .font(.appLabel(.bold))
                            .foregroundStyle(style.fg)
                        if case .lags(let missing) = eval.verdict {
                            Text("Missing key detail: \(missing)")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.appHeading)
                        }
                    }
                    Spacer()
                    Text("Recommended: \(eval.verdict.suggestedRating.rawValue)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(style.fg)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(style.bg))
            }

            Text(card.question)
                .font(.system(size: 14))
                .foregroundStyle(Color.appSecondaryText)

            Divider().overlay(Color.appBorder)

            Text(card.answer)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.appHeading)
                .fixedSize(horizontal: false, vertical: true)

            if !card.keyPoints.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("KEY EXAM POINTS")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color.appPrimaryDeep)

                    ForEach(card.keyPoints, id: \.self) { point in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.appPrimaryDeep.opacity(0.65))
                            Text(point)
                                .font(.system(size: 14))
                                .foregroundStyle(Color.appBody)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.appBackground))
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.appPrimaryDeep)
                        .frame(width: 4)
                }
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.appBorder, lineWidth: 1))
            }

            Spacer()

            HStack {
                Spacer()
                Text("Tap card to flip back")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.appSecondaryText)
            }
        }
        .padding(26)
    }

    // MARK: - Session Complete (4:1349)

    private var sessionCompleteView: some View {
        GeometryReader { proxy in
            let horizontalPad: CGFloat = proxy.size.width < 820 ? 20 : 36
            let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    RevisoBackButton(label: "Back to practice") { dismiss() }
                        .padding(.top, 24)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Flashcards")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                        Text(chapter.title)
                            .font(.system(size: 15))
                            .foregroundStyle(Color.appSecondaryText)
                    }

                    HStack(alignment: .top, spacing: 24) {
                        VStack(spacing: 12) {
                            Spacer()
                            Text("Session complete")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Text("\(totalInitialCards) of \(totalInitialCards) cards reviewed")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(Color.appPrimaryDeep)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, minHeight: 380)
                        .surfaceCard(22)

                        VStack(alignment: .leading, spacing: 20) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Rating summary")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(Color.appHeading)
                                Text(nextReviewSummary)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.appSecondaryText)
                            }

                            ForEach(ReviewRating.allCases) { rating in
                                let count = ratingCounts[rating] ?? 0
                                let denom = max(reviewedCount, 1)
                                let pct = CGFloat(count) / CGFloat(denom)

                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(rating.displayName)
                                            .font(.appBody(.semibold))
                                            .foregroundStyle(rating.accentColor)
                                        Spacer()
                                        Text("\(count) \(count == 1 ? "card" : "cards")")
                                            .font(.system(size: 13))
                                            .foregroundStyle(Color.appBody)
                                    }

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule()
                                                .fill(rating.tintColor)
                                                .frame(height: 5)
                                            Capsule()
                                                .fill(rating.accentColor)
                                                .frame(width: geo.size.width * pct, height: 5)
                                        }
                                    }
                                    .frame(height: 5)
                                }
                            }
                            Spacer()
                        }
                        .padding(24)
                        .frame(width: min(340, contentWidth * 0.36))
                        .frame(minHeight: 380, alignment: .topLeading)
                        .surfaceCard(22)
                    }

                    Divider().overlay(Color.appBorder)

                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            finishButton("Quiz me on this", systemImage: "questionmark.circle", prominent: false) {
                                let target = chapter
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    store.triggerVoicePracticeLaunch(format: .quiz, subjectID: subjectID, chapterID: target.id, topicQuery: nil, questionCount: 8)
                                }
                            }
                            finishButton("Go deeper with Buddy", systemImage: "sparkles", prominent: false) {
                                let title = chapter.title
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    voice.isHUDExpanded = true
                                    voice.submitSpokenOrTypedCommand("AI deep chat about \(title)")
                                }
                            }
                            finishButton("Review again", systemImage: "arrow.counterclockwise", prominent: false) { startFreshQueue() }
                        }
                        finishButton("Done", systemImage: "checkmark", prominent: true) { dismiss() }
                    }
                }
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 32)
            }
        }
    }

    // MARK: - Spaced-Repetition Session Logic

    private func rateCurrentCard(card: FlashcardItem, rating: ReviewRating, narrateNext: Bool = false, source: ReviewLogSource = .manual) {
        clock.touch()
        var updated = card
        SpacedRepetitionEngine.applyReview(to: &updated, rating: rating)
        store.reviewFlashcard(id: card.id, rating: rating, source: source)

        ratingCounts[rating, default: 0] += 1
        reviewedCount += 1
        lastEvaluation = nil
        isFlipped = false

        queue.removeFirst()
        if rating == .again {
            // Re-queue "Again" cards back into the active session so the user actually drills them again.
            queue.append(updated)
        }

        if queue.isEmpty {
            let easyGood = (ratingCounts[.good] ?? 0) + (ratingCounts[.easy] ?? 0)
            let hardCount = ratingCounts[.hard] ?? 0
            let weighted = Double(easyGood * 100 + hardCount * 65) / Double(max(reviewedCount, 1))
            let recallPct = min(100, max(40, Int(round(weighted))))

            let subject = SubjectItem(id: subjectID, name: subjectName, subtitleSummary: "", iconAssetName: "SubjectBookIcon")
            let coveredTopics = DocumentTopicExtractor.uniqueTopics(cards.map(\.topicTitle))
            store.recordPracticeCompletion(
                subject: subject,
                chapter: chapter,
                topicTitles: coveredTopics.isEmpty ? nil : coveredTopics,
                modeLabel: "Flashcards",
                recallScore: recallPct,
                minutesSpent: clock.minutes()
            )
            sessionComplete = true
            if narrateNext || narrative || voice.isHUDExpanded {
                voice.speak("Flashcard session complete! You finished all cards with \(recallPct) percent recall.", resumeAfter: false)
            }
        } else if (narrateNext || narrative || voice.isHUDExpanded), let upcoming = queue.first {
            voice.speak("Next card: \(upcoming.question)", resumeAfter: true)
        }
    }
}
