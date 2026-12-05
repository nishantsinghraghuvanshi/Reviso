import SwiftUI

struct LibraryView: View {
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    @State private var selectedSubjectID: String?
    @State private var selectedBook: BookItem?
    @State private var showAddSubjectModal = false
    @State private var lastAppliedVoiceNavigationNonce: UUID?

    private var activeSubject: SubjectItem? {
        if let id = selectedSubjectID, let found = store.activeSubjects.first(where: { $0.id == id }) {
            return found
        }
        return nil
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let isCompact = proxy.size.width < 860
                let horizontalPad: CGFloat = AppSpacing.screenMargin(isCompact: isCompact)
                let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        if activeSubject != nil {
                            RevisoBackButton(label: "Back to subjects") {
                                store.openLibraryRoot()
                            }
                            .padding(.top, 14)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            if let subject = activeSubject {
                                AiryTitle(lead: subject.name, size: 32)
                            } else {
                                AiryTitle(lead: "Your", accent: "library", size: 32)
                            }
                            if activeSubject == nil {
                                Text("\(store.studentClass.fullLabel) · \(store.activeSubjects.count) \(store.activeSubjects.count == 1 ? "subject" : "subjects")")
                                    .font(.appBody(.regular))
                                    .foregroundStyle(Color.appSecondaryText)
                            }
                        }
                        .padding(.top, 10)

                        if activeSubject == nil {
                            HStack {
                                Spacer()
                                Button {
                                    showAddSubjectModal = true
                                } label: {
                                    Text("+  Add subject")
                                }
                                .buttonStyle(AiryPrimaryButtonStyle(height: 42, fullWidth: false))
                            }
                        }

                        if store.activeSubjects.isEmpty {
                            ContentUnavailableView {
                                Label("No Subjects Added", systemImage: "books.vertical")
                            } description: {
                                Text("Tap Add Subject to populate your \(store.studentClass.fullLabel) Library.")
                            }
                            .frame(maxWidth: .infinity, minHeight: 220)
                        } else if activeSubject == nil {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 260, maximum: 360), spacing: 20)],
                                alignment: .leading,
                                spacing: 18
                            ) {
                                ForEach(Array(store.activeSubjects.enumerated()), id: \.element.id) { index, subject in
                                    subjectCard(subject, index: index)
                                }
                            }
                        }

                        if let subject = activeSubject {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("\(subject.name) books")
                                    .font(.appHeading(.bold))
                                    .foregroundStyle(Color.appHeading)
                                    .padding(.top, 8)

                                let subjectBooks = store.books(for: subject)
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 240, maximum: 280), spacing: 18)],
                                    alignment: .leading,
                                    spacing: 18
                                ) {
                                    ForEach(subjectBooks) { book in
                                        bookCard(book, subject: subject)
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                }
            }

            if showAddSubjectModal {
                AddSubjectModalView(isPresented: $showAddSubjectModal)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showAddSubjectModal)
        .animation(.easeInOut(duration: 0.2), value: selectedSubjectID)
        .navigationDestination(item: $selectedBook) { book in
            BookDetailView(
                book: book,
                subjectName: store.activeSubjects.first(where: { $0.id == book.subjectID })?.name ?? book.disciplineTitle
            )
            .navigationBarHidden(true)
        }
        .onAppear {
            applyVoiceLibraryRouteIfNeeded()
        }
        .onChange(of: store.voiceNavigationNonce) { _, _ in
            applyVoiceLibraryRouteIfNeeded()
        }
        .onChange(of: store.voiceBackNonce) { _, _ in
            if selectedBook == nil, activeSubject != nil {
                store.openLibraryRoot()
            }
        }
    }

    private func applyVoiceLibraryRouteIfNeeded() {
        guard lastAppliedVoiceNavigationNonce != store.voiceNavigationNonce else { return }
        lastAppliedVoiceNavigationNonce = store.voiceNavigationNonce
        selectedSubjectID = store.voiceTargetSubjectID
        selectedBook = store.voiceTargetBook
    }

    private static let pastelPairs: [(String, String)] = [
        ("AppPastel1Start", "AppPastel1End"), ("AppPastel2Start", "AppPastel2End"), ("AppPastel3Start", "AppPastel3End"),
        ("AppPastel4Start", "AppPastel4End"), ("AppPastel5Start", "AppPastel5End"),
    ]

    private func subjectCard(_ subject: SubjectItem, index: Int) -> some View {
        let booksCount = store.books(for: subject).count
        let chaptersCount = store.totalChapterCount(for: subject)
        let pair = Self.pastelPairs[index % Self.pastelPairs.count]
        let readiness = store.readinessPercentage(for: subject)

        return Button {
            selectedSubjectID = subject.id
            store.voiceTargetSubjectID = subject.id
            store.voiceTargetBook = nil
            store.voiceTargetChapter = nil
            store.voiceTargetWorkspaceTab = nil
            store.voiceSelectedTopicID = nil
            store.voiceSelectedTopicTitle = nil
        } label: {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(subject.name)
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color.appInkOnPastel)
                            .lineLimit(1)
                        Text("\(booksCount) \(booksCount == 1 ? "book" : "books") · \(chaptersCount) chapters")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.appInkOnPastelSecondary)
                    }
                    Spacer(minLength: 8)
                    Image(subject.iconAssetName)
                        .resizable()
                        .renderingMode(.template)
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundStyle(Color.appInkOnPastel.opacity(0.6))
                }
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(pair.0), Color(pair.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text("Readiness")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.appSecondaryText)
                    Text(subject.subtitleSummary)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.appHeading)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.appBorder).frame(height: 6)
                        Capsule().fill(readiness < 50 ? Color.revisoDanger : Color.appPrimary)
                            .frame(width: max(6, geo.size.width * CGFloat(readiness) / 100.0), height: 6)
                    }
                }
                .frame(height: 6)
                .padding(.horizontal, 4)

                HStack {
                    Text("\(readiness)% ready")
                        .font(.system(size: 12))
                        .foregroundStyle(readiness < 50 ? Color.revisoDanger : Color.appSecondaryText)
                    Spacer()
                    HStack(spacing: 6) {
                        Text("Open")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(.appLabel(.medium))
                    .foregroundStyle(Color.appHeading)
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(Capsule().fill(Color.appSurface))
                    .overlay(Capsule().stroke(Color.appBorder, lineWidth: 1))
                }
                .padding(.horizontal, 4)
            }
            .padding(14)
            .airyCard(radius: 30)
        }
        .buttonStyle(.plain)
    }

    private func bookCard(_ book: BookItem, subject: SubjectItem) -> some View {
        Button {
            store.voiceTargetChapter = nil
            selectedBook = book
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Text(book.badgeLetter)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 86)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(book.badgeColorHex))
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.disciplineTitle)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(book.tintColorHex))
                )

                // The tinted box already names the subject; skip an identical book title.
                if book.bookTitle.caseInsensitiveCompare(book.disciplineTitle) != .orderedSame {
                    Text(book.bookTitle)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                HStack {
                    Text("\(book.chapters.count) chapters")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.appSecondaryText)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.appCaption(.bold))
                        .foregroundStyle(Color.appPrimary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 222, alignment: .topLeading)
            .airyCard(radius: 28)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Add Subject Modal (4:4404)

struct AddSubjectModalView: View {
    @Environment(AppStore.self) private var store
    @Binding var isPresented: Bool

    @State private var searchQuery = ""
    @State private var pendingSelection: Set<String> = []

    private var filteredSubjects: [SubjectItem] {
        let base = store.availableAddSubjects
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture { isPresented = false }

                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Add subjects from library")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Text("Choose the subjects you'd like to practice.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(Color.appSecondaryText)
                        }
                        Spacer()
                        Button {
                            isPresented = false
                        } label: {
                            Image(systemName: "xmark")
                                .font(.appLabel(.semibold))
                                .foregroundStyle(Color.appSecondaryText)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.appBackground))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Color.appSecondaryText)
                        TextField("Search subjects", text: $searchQuery)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color.appHeading)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .surfaceCard(12)

                    HStack {
                        Text("AVAILABLE SUBJECTS")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(Color.appSecondaryText)
                        Spacer()
                        Text("\(filteredSubjects.count) subjects")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.appSecondaryText)
                    }

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 0) {
                            ForEach(filteredSubjects) { subject in
                                let checked = pendingSelection.contains(subject.id)
                                Button {
                                    if checked {
                                        pendingSelection.remove(subject.id)
                                    } else {
                                        pendingSelection.insert(subject.id)
                                    }
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 20))
                                            .foregroundStyle(checked ? Color.appPrimary : Color.appSecondaryText)
                                        Text(subject.name)
                                            .font(.appBodyLarge(.medium))
                                            .foregroundStyle(Color.appHeading)
                                        Spacer()
                                    }
                                    .padding(.vertical, 14)
                                }
                                .buttonStyle(.plain)

                                Divider().overlay(Color.appBorder)
                            }

                            if filteredSubjects.isEmpty {
                                Text("All available subjects are already in your library.")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Color.appSecondaryText)
                                    .padding(.vertical, 24)
                            }
                        }
                    }
                    .frame(maxHeight: 260)

                    HStack {
                        Text("\(pendingSelection.count) \(pendingSelection.count == 1 ? "subject" : "subjects") selected")
                            .font(.appLabel(.semibold))
                            .foregroundStyle(Color.appHeading)

                        Spacer()

                        Button {
                            isPresented = false
                        } label: {
                            Text("Cancel")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.appHeading)
                                .padding(.horizontal, 18)
                                .frame(height: 40)
                                .surfaceCard(12)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.addSubjects(pendingSelection)
                            isPresented = false
                        } label: {
                            Text("Add Selected")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(pendingSelection.isEmpty ? Color.appPrimary : .white)
                                .padding(.horizontal, 18)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(pendingSelection.isEmpty ? Color.appPrimaryTint : Color.appPrimary)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(pendingSelection.isEmpty)
                    }
                    .padding(.top, 6)
                }
                .padding(28)
                .frame(width: min(540, max(320, proxy.size.width - 40)))
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.appSurface)
                        .shadow(color: .black.opacity(0.18), radius: 28, x: 0, y: 16)
                )
            }
        }
    }
}
