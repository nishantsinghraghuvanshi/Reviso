import SwiftUI

struct DashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var showFullCalendar = false
    @State private var scheduledReviewSession: ScheduledReviewSession?
    @State private var showPicker = false

    private let calendar = Calendar.current

    /// Seven days centred on today: the 3 days before, today, and the 3 days after.
    private var weekDates: [Date] {
        let today = calendar.startOfDay(for: Date())
        return (-3...3).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: calendar.startOfDay(for: Date()))
    }

    private var greetingPrefix: String {
        let hour = calendar.component(.hour, from: Date())
        return hour < 12 ? "Good morning" : (hour < 17 ? "Good afternoon" : "Good evening")
    }

    private var greetingTitle: String {
        let hour = calendar.component(.hour, from: Date())
        let prefix: String
        if hour < 12 {
            prefix = "Good morning"
        } else if hour < 17 {
            prefix = "Good afternoon"
        } else {
            prefix = "Good evening"
        }
        return "\(prefix), \(store.firstName)"
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.width < 860
            let horizontalPad: CGFloat = AppSpacing.screenMargin(isCompact: isCompact)
            let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    AiryTitle(lead: greetingPrefix + ",", accent: store.firstName, size: 32)
                        .padding(.top, 10)

                    revisionScheduleSection(isCompact: isCompact)

                    if isCompact {
                        VStack(spacing: 22) {
                            subjectReadinessSection
                            recentlyStudiedSection
                        }
                        .padding(.bottom, 32)
                    } else {
                        HStack(alignment: .top, spacing: 26) {
                            subjectReadinessSection
                            recentlyStudiedSection
                        }
                        .padding(.bottom, 32)
                    }
                }
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { ReminderScheduler.refresh(enabled: store.remindersEnabled, time: store.reminderTime) }
        .sheet(isPresented: $showFullCalendar) {
            FullCalendarSheet(selectedDate: $selectedDate)
        }
        .sheet(isPresented: $showPicker) {
            RevisionPickerSheet { topic, _ in
                showPicker = false
                // Study opens Practice with this subject, chapter and topic already selected.
                store.practicePreselection = topic
                store.selectedTab = .practice
            }
            .presentationDetents([.large])
        }
        .navigationDestination(item: $scheduledReviewSession) { session in
            switch session.mode {
            case .flashcards(let cards):
                FlashcardPracticeView(
                    subjectName: session.subjectName,
                    subjectID: session.subjectID,
                    chapter: session.chapter,
                    cards: cards,
                    narrative: session.narrative
                )
                .navigationBarHidden(true)
            case .quiz(let questions):
                QuizPracticeView(
                    subjectName: session.subjectName,
                    subjectID: session.subjectID,
                    chapter: session.chapter,
                    questions: questions
                )
                .navigationBarHidden(true)
            }
        }
    }

    // MARK: - Revision Schedule

    private func revisionScheduleSection(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("REVISION SCHEDULE")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Color.appSecondaryText)
                .tracking(1.1)
                .padding(.leading, 16)

            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Text(monthTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.appHeading)

                    Spacer()

                    Button {
                        showFullCalendar = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("Full Calendar")
                                .font(.system(size: 12.5, weight: .bold))
                        }
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.appPrimaryTint))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: isCompact ? 8 : 12) {
                    ForEach(weekDates, id: \.self) { date in
                        dayCell(for: date, isCompact: isCompact)
                    }
                }

                // The banner below the strip follows the selected date.
                dayBanner(isCompact: isCompact)
            }
            .padding(isCompact ? 16 : 22)
            .airyCard(radius: 28)
        }
    }

    /// Figma "hero text backing": rgba(20, 23, 46, 0.56) over the banner gradient.
    private static let heroScrim = Color(red: 20 / 255, green: 23 / 255, blue: 46 / 255).opacity(0.56)

    private enum DayTone { case today, missed, completed, scheduled }

    /// Sessions finished on a given day.
    private func completedCount(on date: Date) -> Int {
        store.studiedTopics.filter { calendar.isDate($0.studiedAt, inSameDayAs: date) }.count
    }

    /// The single number shown under a date, with its colour.
    /// Past days: topics that were due and are still waiting (missed), otherwise sessions completed.
    private func dayPill(for date: Date) -> (text: String, tone: DayTone)? {
        let today = calendar.startOfDay(for: Date())
        let day = calendar.startOfDay(for: date)
        let scheduled = store.dueTopicCount(on: date)
        if calendar.isDate(day, inSameDayAs: today) {
            if scheduled > 0 { return (text: "\(scheduled)", tone: DayTone.today) }
            return nil
        }
        if day < today {
            if scheduled > 0 { return (text: "\(scheduled)", tone: DayTone.missed) }
            let done = completedCount(on: date)
            if done > 0 { return (text: "\(done)", tone: DayTone.completed) }
            return nil
        }
        if scheduled > 0 { return (text: "\(scheduled)", tone: DayTone.scheduled) }
        return nil
    }

    private func dayCell(for date: Date, isCompact: Bool) -> some View {
        let isToday = calendar.isDateInToday(date)
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let pill = dayPill(for: date)

        let weekdayFormatter = DateFormatter()
        weekdayFormatter.dateFormat = "EEE"
        let weekdayLabel = weekdayFormatter.string(from: date).uppercased()
        let dayNum = "\(calendar.component(.day, from: date))"

        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 10) {
                Text(weekdayLabel)
                    .font(.system(size: isCompact ? 10.5 : 11.5, weight: .bold))
                    .foregroundStyle(isToday ? Color(red: 0.88, green: 0.85, blue: 1.0) : Color.appSecondaryText)

                Text(dayNum)
                    .font(.system(size: isToday ? 23 : 22, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? .white : Color.appHeading)

                if let pill {
                    Text(pill.text)
                        .font(.system(size: isCompact ? 10 : 10.5, weight: .bold))
                        .foregroundStyle(pillForeground(pill.tone))
                        .padding(.horizontal, isCompact ? 8 : 11)
                        .frame(height: 20)
                        .background(Capsule().fill(pillBackground(pill.tone)))
                } else {
                    Text("—")
                        .font(.appCaption(.regular))
                        .foregroundStyle(isToday ? Color.white.opacity(0.7) : Color.appSecondaryText)
                        .frame(height: 20)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: isCompact ? 108 : 122)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isToday ? Color.appPrimaryDeep : Color.appBackground)
            )
            .overlay {
                // Today is always the dark cell; another selected day gets an outline.
                if isSelected && !isToday {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.appPrimaryDeep, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func pillForeground(_ tone: DayTone) -> Color {
        switch tone {
        case .today: return .white
        case .missed: return Color.revisoDanger
        case .completed: return Color.revisoSuccess
        case .scheduled: return Color.appPrimaryDeep
        }
    }

    private func pillBackground(_ tone: DayTone) -> Color {
        switch tone {
        case .today: return Color.white.opacity(0.24)
        case .missed: return Color.revisoDangerTint
        case .completed: return Color.revisoSuccessTint
        case .scheduled: return Color.appPrimaryTint
        }
    }

    // MARK: - Day banner (inside the schedule card)

    @ViewBuilder
    private func dayBanner(isCompact: Bool) -> some View {
        if calendar.isDateInToday(selectedDate) {
            todayBanner(isCompact: isCompact)
        } else {
            otherDayBanner(isCompact: isCompact)
        }
    }

    private func todayBanner(isCompact: Bool) -> some View {
        let dueToday = store.dueTopicCount(on: Date())
        let hasProgress = !store.studiedTopics.isEmpty || !store.savedNotes.isEmpty || !store.savedFlashcards.isEmpty || !store.savedMindMaps.isEmpty
        let eyebrow = dueToday > 0 ? "NEXT UP" : "GET STARTED"

        let headline: String
        let subhead: String
        if dueToday > 0 {
            headline = "Revise \(dueToday) topic\(dueToday == 1 ? "" : "s") due today"
            subhead = "Pick a subject, then a topic. Reviso reschedules each one from how well you recall it."
        } else if hasProgress {
            headline = "Continue revising"
            subhead = "Open your Library to import notes, explore mind maps, or start a practice session."
        } else {
            headline = "Add a subject or upload notes"
            subhead = "Set up your \(store.studentClass.fullLabel) Library to generate flashcards, quizzes and revision schedules."
        }

        let hasTopics = !store.topicSchedules.isEmpty
        let buttonTitle = dueToday > 0 ? "Study next topic" : (hasTopics ? "Practice a topic" : "Go to Library")
        let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 20))

        return AiryHeroCard(radius: 22, scrim: Self.heroScrim) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text(eyebrow)
                        .font(.appCaption(.medium))
                        .opacity(0.85)
                    Text(headline)
                        .font(.system(size: 26, weight: .semibold))
                    Text(subhead)
                        .font(.appBody(.regular))
                        .opacity(0.9)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !isCompact { Spacer(minLength: 12) }
                Button {
                    if hasTopics { showPicker = true } else { store.openLibraryRoot() }
                } label: {
                    Text("\(buttonTitle) \u{203A}")
                }
                .buttonStyle(AiryPrimaryButtonStyle(height: 42, fullWidth: false))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(minHeight: isCompact ? 160 : 140, alignment: .leading)
        }
    }

    private func otherDayBanner(isCompact: Bool) -> some View {
        let today = calendar.startOfDay(for: Date())
        let day = calendar.startOfDay(for: selectedDate)
        let isPast = day < today
        let scheduled = store.dueTopicCount(on: day)
        let done = completedCount(on: day)
        let offset = calendar.dateComponents([.day], from: today, to: day).day ?? 0

        let eyebrow: String
        switch offset {
        case -1: eyebrow = "YESTERDAY"
        case 1: eyebrow = "TOMORROW"
        case ..<0: eyebrow = "\(-offset) DAYS AGO"
        default: eyebrow = "IN \(offset) DAYS"
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMMM"
        let headline = formatter.string(from: day)

        // Counts only: the topics themselves are listed in the Study Next Topic flow.
        var chips: [(text: String, color: Color)] = []
        if isPast {
            if scheduled > 0 { chips.append(("\(scheduled) missed", Color.revisoDanger)) }
            if done > 0 { chips.append(("\(done) completed", Color.revisoSuccess)) }
        } else if scheduled > 0 {
            chips.append(("\(scheduled) scheduled", Color.appPrimary))
        }
        let showRevise = isPast && scheduled > 0
        let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 20))

        return AiryHeroCard(radius: 22, scrim: Self.heroScrim) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text(eyebrow)
                        .font(.appCaption(.medium))
                        .opacity(0.85)
                    Text(headline)
                        .font(.system(size: 26, weight: .semibold))
                    if chips.isEmpty {
                        Text("Nothing scheduled.")
                            .font(.appBody(.regular))
                            .opacity(0.9)
                    } else {
                        HStack(spacing: 8) {
                            ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                                HStack(spacing: 7) {
                                    Circle().fill(chip.color).frame(width: 7, height: 7)
                                    Text(chip.text).font(.appLabel(.medium))
                                }
                                .padding(.leading, 12)
                                .padding(.trailing, 14)
                                .frame(height: 32)
                                .background(Capsule().fill(Color.white.opacity(0.24)))
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                if !isCompact { Spacer(minLength: 12) }
                if showRevise {
                    Button {
                        showPicker = true
                    } label: {
                        Text("Revise missed \u{203A}")
                    }
                    .buttonStyle(AiryPrimaryButtonStyle(height: 42, fullWidth: false))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 22)
            .frame(minHeight: isCompact ? 160 : 140, alignment: .leading)
        }
    }

    private func launchTopicSession(_ item: TopicScheduleItem, kind: TopicSessionKind) {
        guard let location = store.chapterLocation(forChapterID: item.chapterID) else { return }
        func start(_ mode: ScheduledReviewSession.Mode, narrative: Bool = false) {
            scheduledReviewSession = ScheduledReviewSession(subjectName: location.subject.name, subjectID: location.subject.id,
                                                            chapter: location.chapter, mode: mode, narrative: narrative)
        }
        if kind == .quiz {
            let questions = store.quizQuestions(forScheduledTopic: item)
            if !questions.isEmpty { start(.quiz(questions)); return }
        }
        let cards = store.cards(forScheduledTopic: item)
        if !cards.isEmpty {
            if kind == .buddy { voice.isHUDExpanded = true }   // Buddy opens beside the session and speaks the first question
            start(.flashcards(cards), narrative: kind == .buddy)
        } else if kind != .quiz, case let questions = store.quizQuestions(forScheduledTopic: item), !questions.isEmpty {
            start(.quiz(questions))
        } else {
            store.selectedTab = .practice
        }
    }

    // MARK: - Bottom 2-Column Grid

    private var subjectReadinessSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SUBJECT READINESS")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Color.appSecondaryText)
                .tracking(1.1)
                .padding(.leading, 16)

            // Figma: bars spread edge to edge (space-between), sitting on the card's bottom padding.
            let subjects = Array(store.activeSubjects)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(subjects.enumerated()), id: \.element.id) { index, subject in
                    let pct = store.readinessPercentage(for: subject)
                    if index > 0 { Spacer(minLength: 8) }
                    VStack(spacing: 9) {
                        Text("\(pct)%")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(pct < 50 ? Color.revisoDanger : Color.appHeading)
                        ReadinessBar(fraction: Double(pct) / 100.0, isLow: pct < 50, width: 44, height: 110)
                        Text(String(subject.name.prefix(3)))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.appSecondaryText)
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, minHeight: 214, maxHeight: 214, alignment: .bottom)
            .airyCard(radius: 28)
        }
    }

    /// "Science · Flashcards · 6 min · 2 hr. ago"
    private func recentDetail(_ record: StudiedTopicRecord) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let when = formatter.localizedString(for: record.studiedAt, relativeTo: Date())
        let time = record.minutesSpent == 0 ? "under a minute" : "\(record.minutesSpent) min"
        return "\(record.subjectName) · \(record.modeLabel) · \(time) · \(when)"
    }

    /// The topics covered, when the session covered any beyond the chapter itself.
    private func recentTopics(_ record: StudiedTopicRecord) -> String? {
        let names = (record.topicNames ?? []).filter { record.chapterTitle.range(of: $0, options: .caseInsensitive) == nil }
        guard !names.isEmpty else { return nil }
        return names.prefix(2).joined(separator: ", ") + (names.count > 2 ? " +\(names.count - 2) more" : "")
    }

    private var recentlyStudiedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RECENTLY STUDIED")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Color.appSecondaryText)
                .tracking(1.1)
                .padding(.leading, 16)

            Group {
                if store.studiedTopics.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        ZStack {
                            Circle()
                                .fill(Color.appPrimaryTint)
                                .frame(width: 44, height: 44)
                            Image(systemName: "book")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Color.appPrimaryDeep)
                        }
                        Text("No topics studied yet")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                            .padding(.top, 2)
                        Text("Your recently opened chapters and completed sessions will appear here.")
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(Color.appSecondaryText)
                            .multilineTextAlignment(.center)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, minHeight: 214)
                    .padding(.horizontal, 24)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(store.studiedTopics.prefix(4)) { record in
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.chapterTitle)
                                        .font(.appBodyLarge(.bold))
                                        .foregroundStyle(Color.appHeading)
                                        .lineLimit(1)

                                    Text(recentDetail(record))
                                        .font(.system(size: 12.5, weight: .regular))
                                        .foregroundStyle(Color.appSecondaryText)
                                        .lineLimit(1)

                                    if let topics = recentTopics(record) {
                                        Text(topics)
                                            .font(.appCaption(.regular))
                                            .foregroundStyle(Color.appSecondaryText)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 8)
                                Text("\(record.recallScore)%")
                                    .font(.appCaption(.semibold))
                                    .foregroundStyle(Color.appPrimaryDeep)
                                    .padding(.horizontal, 14)
                                    .frame(height: 26)
                                    .background(Capsule().fill(Color.appPrimaryTint))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, minHeight: 214, alignment: .topLeading)
                }
            }
            .airyCard(radius: 28)
        }
    }
}

