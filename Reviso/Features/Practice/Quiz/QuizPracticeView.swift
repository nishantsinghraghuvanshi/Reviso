import SwiftUI

struct QuizPracticeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    let subjectName: String
    let subjectID: String
    let chapter: ChapterItem
    let questions: [QuizQuestionItem]
    var initialOralMode: Bool = false

    @State private var activeQuestions: [QuizQuestionItem] = []
    @State private var currentIndex = 0
    @State private var selectedOptionIndex: Int?
    @State private var hasChecked = false
    @State private var answersByQuestionID: [UUID: Int] = [:]
    @State private var sessionComplete = false
    @State private var isOralQuiz = false
    @State private var autoAdvanceTask: Task<Void, Never>? = nil
    @State private var clock = SessionClock()
    @State private var addedMissedCount: Int?

    private var currentQuestion: QuizQuestionItem? {
        activeQuestions.indices.contains(currentIndex) ? activeQuestions[currentIndex] : nil
    }

    private var correctCount: Int {
        activeQuestions.filter { answersByQuestionID[$0.id] == $0.correctIndex }.count
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            if sessionComplete {
                sessionCompleteView
            } else if let q = currentQuestion {
                questionView(q)
            }
        }
        .onAppear {
            isOralQuiz = initialOralMode || voice.voiceGuidedSession || voice.isHUDExpanded || voice.isContinuousMode
            startQuiz(with: questions)
            syncVoiceContext()
            if isOralQuiz {
                voice.voiceGuidedSession = false
                voice.isContinuousMode = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    readCurrentQuestionAloud()
                }
            }
        }
        .buddyVoiceBar(active: isOralQuiz && (voice.isHUDExpanded || voice.isContinuousMode))
        .onDisappear {
            autoAdvanceTask?.cancel()
            if isOralQuiz { voice.stopListening(); voice.stopSpeaking(); voice.isContinuousMode = false }
        }
        .onChange(of: currentIndex) { _, _ in syncVoiceContext() }
        .onChange(of: hasChecked) { _, _ in syncVoiceContext() }
        .onChange(of: sessionComplete) { _, _ in syncVoiceContext() }
        .onChange(of: voice.latestCommand) { _, envelope in
            guard let envelope else { return }
            switch envelope.action {
            case .readQuestion:
                readCurrentQuestionAloud()
            case .selectQuizOption(let idx):
                if let q = currentQuestion, !hasChecked, q.options.indices.contains(idx) {
                    selectedOptionIndex = idx
                    if isOralQuiz {
                        evaluateOption(idx, for: q)
                    }
                }
            case .matchQuizAnswerByText(let spoken):
                if let q = currentQuestion, !hasChecked,
                   let idx = LearningService.matchSpokenAnswerToOptionIndex(spoken: spoken, options: q.options) {
                    selectedOptionIndex = idx
                    evaluateOption(idx, for: q)
                } else {
                    voice.speak("Say Option A, B, C, or D, or speak the answer.", resumeAfter: true)
                }
            case .checkQuizAnswer:
                if let q = currentQuestion, !hasChecked, let picked = selectedOptionIndex {
                    evaluateOption(picked, for: q)
                } else if selectedOptionIndex == nil {
                    voice.speak("Please choose Option A, B, C, or D first.")
                }
            case .explainWrongQuizAnswer:
                if let q = currentQuestion, hasChecked || answersByQuestionID[q.id] != nil {
                    let msg = "Correct answer: \(q.options[q.correctIndex]). \(q.explanation)"
                    voice.lastWrongQuestionExplanation = msg
                    voice.speak(msg)
                } else if let lastWrong = activeQuestions.last(where: { answersByQuestionID[$0.id] != nil && answersByQuestionID[$0.id] != $0.correctIndex }) {
                    let msg = "In \"\(lastWrong.question)\", the correct answer is \(lastWrong.options[lastWrong.correctIndex]). \(lastWrong.explanation)"
                    voice.lastWrongQuestionExplanation = msg
                    voice.speak(msg)
                } else {
                    voice.speak("Select and check an answer first, and I will explain why.")
                }
            case .askAnotherQuizQuestion:
                let extra = LearningService.generateQuizQuestions(
                    chapter: chapter,
                    topicQuery: currentQuestion?.topicTitle,
                    count: 1,
                    harder: false,
                    store: store
                )
                if let newQ = extra.first {
                    let insertIdx = min(currentIndex + 1, activeQuestions.count)
                    activeQuestions.insert(newQ, at: insertIdx)
                    currentIndex = insertIdx
                    selectedOptionIndex = nil
                    hasChecked = false
                    readCurrentQuestionAloud()
                }
            case .makeQuizHarder:
                let remainingCount = max(3, activeQuestions.count - currentIndex)
                let harderQs = LearningService.generateQuizQuestions(
                    chapter: chapter,
                    topicQuery: currentQuestion?.topicTitle ?? chapter.title,
                    count: remainingCount,
                    harder: true,
                    store: store
                )
                if !harderQs.isEmpty {
                    let prefixCompleted = Array(activeQuestions.prefix(currentIndex))
                    activeQuestions = prefixCompleted + harderQs
                    selectedOptionIndex = nil
                    hasChecked = false
                    voice.speak("Upgraded quiz to harder CBSE application questions.")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        readCurrentQuestionAloud()
                    }
                }
            case .switchQuizToOralMode:
                isOralQuiz = true
                voice.isContinuousMode = true
                readCurrentQuestionAloud()
            case .nextQuizQuestion:
                autoAdvanceTask?.cancel()
                if hasChecked {
                    advanceQuestion()
                    if sessionComplete {
                        voice.speak("Quiz complete. You scored \(correctCount) out of \(activeQuestions.count).", resumeAfter: false)
                    } else if isOralQuiz {
                        readCurrentQuestionAloud()
                    }
                }
            case .reviewWrongQuizQuestions:
                autoAdvanceTask?.cancel()
                let wrong = activeQuestions.filter { answersByQuestionID[$0.id] != $0.correctIndex }
                if !wrong.isEmpty {
                    startQuiz(with: wrong)
                    syncVoiceContext()
                }
            case .closeSession:
                autoAdvanceTask?.cancel()
                dismiss()
            default:
                break
            }
        }
    }

    private func readCurrentQuestionAloud() {
        guard let q = currentQuestion else { return }
        let letters = ["A", "B", "C", "D"]
        let optsText = q.options.enumerated().map { idx, opt in
            let letter = letters.indices.contains(idx) ? letters[idx] : "\(idx + 1)"
            return "Option \(letter): \(opt)"
        }.joined(separator: ". ")
        voice.speak("Question \(currentIndex + 1): \(q.question). \(optsText)", resumeAfter: isOralQuiz)
    }

    private func evaluateOption(_ picked: Int, for q: QuizQuestionItem) {
        clock.touch()
        autoAdvanceTask?.cancel()
        answersByQuestionID[q.id] = picked
        hasChecked = true
        let letters = ["A", "B", "C", "D"]
        let correctLetter = letters.indices.contains(q.correctIndex) ? letters[q.correctIndex] : ""
        let explanationMsg = "The correct answer is Option \(correctLetter), \(q.options[q.correctIndex]). \(q.explanation)"
        if picked == q.correctIndex {
            voice.speak("Correct! \(q.explanation)", resumeAfter: false)
        } else {
            voice.lastWrongQuestionExplanation = explanationMsg
            voice.speak("Incorrect. \(explanationMsg)", resumeAfter: false)
        }

        guard isOralQuiz else { return }
        let answeredQuestionID = q.id
        autoAdvanceTask = Task { @MainActor in
            while voice.isSpeaking && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
            }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, currentQuestion?.id == answeredQuestionID, hasChecked, !sessionComplete else { return }
            advanceQuestion()
            if sessionComplete {
                voice.speak("Quiz complete. You scored \(correctCount) out of \(activeQuestions.count).", resumeAfter: false)
            } else {
                readCurrentQuestionAloud()
            }
        }
    }

    private func syncVoiceContext() {
        voice.screenContext = .quiz(
            chapterTitle: chapter.title,
            optionCount: currentQuestion?.options.count ?? 4,
            hasChecked: hasChecked,
            sessionComplete: sessionComplete
        )
    }

    private func startQuiz(with list: [QuizQuestionItem]) {
        activeQuestions = list
        currentIndex = 0
        selectedOptionIndex = nil
        hasChecked = false
        answersByQuestionID = [:]
        sessionComplete = list.isEmpty
        clock = SessionClock()
        addedMissedCount = nil
    }

    private func questionView(_ q: QuizQuestionItem) -> some View {
        GeometryReader { proxy in
            let horizontalPad: CGFloat = proxy.size.width < 820 ? 20 : 36
            let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    RevisoBackButton(label: "Back to practice") { dismiss() }
                        .padding(.top, 24)

                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Quiz")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Text(chapter.title)
                                .font(.system(size: 14))
                                .foregroundStyle(Color.appSecondaryText)
                        }

                        Spacer()

                        Text(isOralQuiz ? "Oral Quiz · Question \(currentIndex + 1) of \(activeQuestions.count)" : "Question \(currentIndex + 1) of \(activeQuestions.count)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Color.appPrimaryDeep)
                            .padding(.horizontal, 16)
                            .frame(height: 32)
                            .background(Capsule().fill(Color.appPrimaryTint))
                    }

                    // Progress bar
                    GeometryReader { geo in
                        let pct = Double(currentIndex + 1) / Double(max(activeQuestions.count, 1))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.appPrimaryTint).frame(height: 6)
                            Capsule().fill(Color.appPrimaryDeep).frame(width: geo.size.width * pct, height: 6)
                        }
                    }
                    .frame(height: 6)

                    // Question Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("MULTIPLE CHOICE")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(Color.appPrimaryDeep)

                        Text(q.question)
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard(20)

                    // Options 2x2 Grid
                    let letters = ["A", "B", "C", "D"]
                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)],
                        spacing: 16
                    ) {
                        ForEach(Array(q.options.enumerated()), id: \.offset) { idx, option in
                            optionCard(
                                letter: letters[safe: idx] ?? "\(idx + 1)",
                                text: option,
                                index: idx,
                                question: q
                            )
                        }
                    }

                    if hasChecked, let picked = selectedOptionIndex {
                        let isCorrect = picked == q.correctIndex
                        let correctLetter = letters[safe: q.correctIndex] ?? ""

                        HStack(alignment: .top, spacing: 14) {
                            Text(isCorrect ? "Correct" : "Incorrect")
                                .font(.appLabel(.bold))
                                .foregroundStyle(isCorrect ? Color("RatingEasy") : Color.appDestructive)
                                .padding(.horizontal, 14)
                                .frame(height: 30)
                                .background(RoundedRectangle(cornerRadius: 8).fill(isCorrect ? Color("RatingEasyTint") : Color("RatingAgainTint")))

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Correct answer: \(correctLetter) · \(q.options[q.correctIndex])")
                                    .font(.appBody(.semibold))
                                    .foregroundStyle(Color.appHeading)
                                Text(q.explanation)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Color.appSecondaryText)
                            }
                            Spacer()
                        }
                        .padding(18)
                        .surfaceCard(16)
                    }

                    Divider().overlay(Color.appBorder).padding(.top, 8)

                    HStack {
                        Spacer()
                        if !hasChecked {
                            Button {
                                guard let picked = selectedOptionIndex else { return }
                                answersByQuestionID[q.id] = picked
                                hasChecked = true
                            } label: {
                                Text("Check Answer")
                                    .font(.appBodyLarge(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 240, height: 50)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(selectedOptionIndex == nil ? Color.appBorder : Color.appPrimaryDeep))
                            }
                            .buttonStyle(.plain)
                            .disabled(selectedOptionIndex == nil)
                        } else {
                            Button {
                                advanceQuestion()
                            } label: {
                                Text(currentIndex + 1 == activeQuestions.count ? "Submit" : "Next Question")
                                    .font(.appBodyLarge(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 240, height: 50)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.appPrimaryDeep))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .padding(.bottom, 28)
                }
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func optionCard(letter: String, text: String, index: Int, question: QuizQuestionItem) -> some View {
        let isPicked = selectedOptionIndex == index
        let isCorrectOption = index == question.correctIndex

        let bgColor: Color
        let borderColor: Color
        if hasChecked {
            if isCorrectOption {
                bgColor = Color("RatingEasyTint")
                borderColor = Color("RatingEasy")
            } else if isPicked {
                bgColor = Color("RatingAgainTint")
                borderColor = Color.appDestructive
            } else {
                bgColor = Color.appSurface
                borderColor = Color.appBorder
            }
        } else {
            bgColor = isPicked ? Color.appPrimaryTint : Color.appSurface
            borderColor = isPicked ? Color.appPrimaryDeep : Color.appBorder
        }

        return Button {
            guard !hasChecked else { return }
            selectedOptionIndex = index
        } label: {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(hasChecked && isCorrectOption ? Color.appSurface : Color.appPrimaryTint)
                        .frame(width: 34, height: 34)
                    if hasChecked && isCorrectOption {
                        Image(systemName: "checkmark")
                            .font(.appLabel(.bold))
                            .foregroundStyle(Color("RatingEasy"))
                    } else if hasChecked && isPicked && !isCorrectOption {
                        Image(systemName: "xmark")
                            .font(.appLabel(.bold))
                            .foregroundStyle(Color.appDestructive)
                    } else {
                        Text(letter)
                            .font(.appBody(.bold))
                            .foregroundStyle(Color.appPrimaryDeep)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(text)
                        .font(.appBodyLarge(.medium))
                        .foregroundStyle(Color.appHeading)
                        .multilineTextAlignment(.leading)

                    if hasChecked && isPicked {
                        Text("Your answer")
                            .font(.appCaption(.bold))
                            .foregroundStyle(Color.appHeading)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16).fill(bgColor))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(borderColor, lineWidth: isPicked || (hasChecked && isCorrectOption) ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Session Complete (4:1511)

    private var sessionCompleteView: some View {
        let wrongQuestions = activeQuestions.filter { answersByQuestionID[$0.id] != $0.correctIndex }

        return GeometryReader { proxy in
            let horizontalPad: CGFloat = proxy.size.width < 820 ? 20 : 36
            let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    RevisoBackButton(label: "Back to practice") { dismiss() }
                        .padding(.top, 24)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Quiz")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                        Text(chapter.title)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color.appSecondaryText)
                    }

                    HStack(alignment: .top, spacing: 24) {
                        // Left Summary Score Card
                        VStack(spacing: 20) {
                            Text("Session complete")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color.appHeading)

                            ZStack {
                                Circle()
                                    .fill(Color.appPrimaryTint)
                                    .frame(width: 150, height: 150)
                                VStack(spacing: 4) {
                                    Text("\(correctCount) / \(activeQuestions.count)")
                                        .font(.system(size: 36, weight: .bold))
                                        .foregroundStyle(Color.appPrimaryDeep)
                                    Text("correct")
                                        .font(.system(size: 14))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                            }

                            HStack(spacing: 28) {
                                statCol(value: "\(activeQuestions.count)", label: "Answered", color: Color.appHeading)
                                statCol(value: "\(correctCount)", label: "Correct", color: Color("RatingEasy"))
                                statCol(value: "\(wrongQuestions.count)", label: "Incorrect", color: Color.appDestructive)
                            }
                            Spacer()
                        }
                        .padding(28)
                        .frame(width: min(360, contentWidth * 0.36))
                        .frame(minHeight: 390, alignment: .top)
                        .surfaceCard(22)

                        // Right Review Your Answers Card
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Review Your Answers")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Text("All \(activeQuestions.count) questions answered")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.appSecondaryText)

                            let letters = ["A", "B", "C", "D"]
                            ForEach(Array(activeQuestions.enumerated()), id: \.element.id) { idx, q in
                                let pickedIdx = answersByQuestionID[q.id] ?? 0
                                let isCorrect = pickedIdx == q.correctIndex
                                let pickedLetter = letters[safe: pickedIdx] ?? ""
                                let correctLetter = letters[safe: q.correctIndex] ?? ""

                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundStyle(isCorrect ? Color("RatingEasy") : Color.appDestructive)
                                        .padding(.top, 2)

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 10) {
                                            Text("Question \(idx + 1)")
                                                .font(.system(size: 13.5, weight: .bold))
                                                .foregroundStyle(Color.appHeading)
                                            Text(isCorrect ? "Correct" : "Incorrect")
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundStyle(isCorrect ? Color("RatingEasy") : Color.appDestructive)
                                        }
                                        Text(q.question)
                                            .font(.system(size: 13))
                                            .foregroundStyle(Color.appHeading)
                                        Text("Your answer: \(pickedLetter) · \(q.options[safe: pickedIdx] ?? "")")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(Color.appBody)
                                        Text("Correct answer: \(correctLetter) · \(q.options[q.correctIndex])")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(Color.appBody)
                                    }
                                    Spacer()
                                }
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 14).fill(isCorrect ? Color("RatingEasyTint") : Color("RatingAgainTint")))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(isCorrect ? Color("RatingEasy").opacity(0.45) : Color.appDestructive.opacity(0.45), lineWidth: 1))
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .surfaceCard(22)
                    }

                    Divider().overlay(Color.appBorder)

                    VStack(spacing: 12) {
                        if !wrongQuestions.isEmpty {
                            HStack(spacing: 12) {
                                resultButton("Retry wrong questions", systemImage: "arrow.counterclockwise", prominent: false) { startQuiz(with: wrongQuestions) }
                                resultButton(addedMissedCount.map { $0 > 0 ? "Added \($0) to flashcards" : "Already in your flashcards" } ?? "Add mistakes to flashcards",
                                             systemImage: addedMissedCount == nil ? "rectangle.stack.badge.plus" : "checkmark", prominent: false) {
                                    if addedMissedCount == nil { addedMissedCount = store.addFlashcardsFromQuizMistakes(wrongQuestions) }
                                }
                            }
                        }
                        resultButton("Back to Topic", systemImage: "chevron.left", prominent: true) { dismiss() }
                    }
                    .padding(.bottom, 32)
                }
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func resultButton(_ title: String, systemImage: String, prominent: Bool, action: @escaping () -> Void) -> some View {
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

    private func statCol(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color.appSecondaryText)
        }
    }

    private func advanceQuestion() {
        clock.touch()
        if currentIndex + 1 < activeQuestions.count {
            currentIndex += 1
            selectedOptionIndex = nil
            hasChecked = false
        } else {
            let scorePct = Int(round((Double(correctCount) / Double(max(activeQuestions.count, 1))) * 100))
            let subject = SubjectItem(id: subjectID, name: subjectName, subtitleSummary: "", iconAssetName: "SubjectBookIcon")
            let coveredTopics = DocumentTopicExtractor.uniqueTopics(activeQuestions.map(\.topicTitle))
            store.recordPracticeCompletion(
                subject: subject,
                chapter: chapter,
                topicTitles: coveredTopics.isEmpty ? nil : coveredTopics,
                modeLabel: "Quiz",
                recallScore: scorePct,
                minutesSpent: clock.minutes()
            )
            sessionComplete = true
        }
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
