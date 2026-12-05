import SwiftUI

struct BookDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    let book: BookItem
    let subjectName: String

    @State private var ascendingOrder = true
    @State private var isGridView = true
    @State private var selectedChapter: ChapterItem?
    @State private var initialWorkspaceTab: ChapterWorkspaceTab = .notes
    @State private var selectedMaterialKind: ChapterWorkspaceTab?
    @State private var lastAppliedVoiceNavigationNonce: UUID?

    private func materialCount(_ kind: ChapterWorkspaceTab) -> Int {
        store.materialSections(forSubjectID: book.subjectID).reduce(0) { $0 + $1.count(for: kind) }
    }

    private var sortedChapters: [ChapterItem] {
        ascendingOrder ? book.chapters : book.chapters.reversed()
    }

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            GeometryReader { proxy in
                let isCompact = proxy.size.width < 860
                let horizontalPad: CGFloat = AppSpacing.screenMargin(isCompact: isCompact)
                let contentWidth = max(300, proxy.size.width - horizontalPad * 2)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Back
                        RevisoBackButton(label: "Back to books") {
                            dismiss()
                        }
                        .padding(.top, 20)

                        // Lavender Hero Banner
                        VStack(alignment: .leading, spacing: 6) {
                            // Subject name, then book name; no repeat when they are the same.
                            if book.bookTitle.caseInsensitiveCompare(subjectName) != .orderedSame {
                                Text(subjectName.uppercased())
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color.appPrimary)
                            }

                            Text(book.bookTitle)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.appPrimaryTint)
                        )

                        // Material Shortcut Cards
                        HStack(spacing: 16) {
                            materialShortcutCard(
                                title: "Notes",
                                countText: "\(materialCount(.notes)) \(materialCount(.notes) == 1 ? "item" : "items")",
                                icon: "doc.text",
                                iconBg: Color.appPrimaryTint,
                                iconTint: Color.appPrimary,
                                tab: .notes
                            )
                            materialShortcutCard(
                                title: "Mind Maps",
                                countText: "\(materialCount(.mindMaps)) \(materialCount(.mindMaps) == 1 ? "map" : "maps")",
                                icon: "point.3.connected.trianglepath.dotted",
                                iconBg: Color(red: 0.91, green: 0.945, blue: 1.0),
                                iconTint: Color(red: 0.23, green: 0.51, blue: 0.96),
                                tab: .mindMaps
                            )
                            materialShortcutCard(
                                title: "Flashcards",
                                countText: "\(materialCount(.flashcards)) \(materialCount(.flashcards) == 1 ? "card" : "cards")",
                                icon: "square.on.square",
                                iconBg: Color(red: 0.918, green: 0.953, blue: 0.925),
                                iconTint: Color("RatingEasy"),
                                tab: .flashcards
                            )
                        }

                        // Chapters Section
                        Text("Chapters")
                            .font(.appHeading(.bold))
                            .foregroundStyle(Color.appHeading)
                            .padding(.top, 8)

                        HStack(spacing: 12) {
                            Text("All Chapters")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.appPrimary)
                                .padding(.horizontal, 16)
                                .frame(height: 36)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.appPrimaryTint))

                            Text("\(book.chapters.count) chapters")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Color.appSecondaryText)

                            Spacer()

                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    ascendingOrder.toggle()
                                }
                            } label: {
                                Text("Chapter number  ↕")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.appBody)
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .surfaceCard(10)
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 4) {
                                Button {
                                    isGridView = true
                                } label: {
                                    Image(systemName: "square.grid.2x2")
                                        .font(.appBody(.medium))
                                        .foregroundStyle(isGridView ? Color.appPrimary : Color.appSecondaryText)
                                        .frame(width: 34, height: 30)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(isGridView ? Color.appSurface : Color.clear))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    isGridView = false
                                } label: {
                                    Image(systemName: "list.bullet")
                                        .font(.appBody(.medium))
                                        .foregroundStyle(!isGridView ? Color.appPrimary : Color.appSecondaryText)
                                        .frame(width: 34, height: 30)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(!isGridView ? Color.appSurface : Color.clear))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(3)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.appPrimaryTint))
                        }

                        if isGridView {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 230, maximum: 275), spacing: 18)],
                                alignment: .leading,
                                spacing: 18
                            ) {
                                ForEach(sortedChapters) { chapter in
                                    chapterGridCard(chapter)
                                }
                            }
                        } else {
                            VStack(spacing: 12) {
                                ForEach(sortedChapters) { chapter in
                                    chapterListRow(chapter)
                                }
                            }
                        }
                    }
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                }
            }

        }
        .navigationDestination(item: $selectedMaterialKind) { kind in
            SubjectMaterialsView(subjectID: book.subjectID, subjectName: subjectName, kind: kind)
                .navigationBarHidden(true)
        }
        .navigationDestination(item: $selectedChapter) { chapter in
            ChapterWorkspaceView(
                chapter: chapter,
                book: book,
                subjectName: subjectName,
                initialTab: initialWorkspaceTab
            )
            .navigationBarHidden(true)
        }
        .onAppear {
            store.voiceTargetBook = book
            voice.screenContext = .bookDetail(bookTitle: book.bookTitle, chapterTitles: book.chapters.map(\.title))
            openVoiceChapterIfNeeded()
        }
        .onChange(of: store.voiceNavigationNonce) { _, _ in
            openVoiceChapterIfNeeded()
        }
        .onChange(of: store.voiceBackNonce) { _, _ in
            if selectedChapter == nil {
                dismiss()
            }
        }
    }

    private func openVoiceChapterIfNeeded() {
        guard lastAppliedVoiceNavigationNonce != store.voiceNavigationNonce else { return }
        lastAppliedVoiceNavigationNonce = store.voiceNavigationNonce
        if let target = store.voiceTargetChapter,
           book.chapters.contains(where: { $0.id == target.id }),
           selectedChapter?.id != target.id {
            selectedChapter = target
        }
    }

    private func materialShortcutCard(
        title: String,
        countText: String,
        icon: String,
        iconBg: Color,
        iconTint: Color,
        tab: ChapterWorkspaceTab
    ) -> some View {
        Button {
            selectedMaterialKind = tab
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(iconBg)
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.appBodyLarge(.semibold))
                        .foregroundStyle(iconTint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.appHeading)
                    Text(countText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.appBody)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.appCaption(.bold))
                    .foregroundStyle(Color.appPrimary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: 270, minHeight: 58)
            .surfaceCard(14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("subject-material-shortcut-\(tab.rawValue)")
    }

    private func chapterGridCard(_ chapter: ChapterItem) -> some View {
        Button {
            initialWorkspaceTab = .notes
            selectedChapter = chapter
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ChapterIllustrationHeader(kind: chapter.illustration, chapterNumber: chapter.number)
                    .frame(height: 108)
                    .clipped()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(String(format: "CHAPTER %02d", chapter.number))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.appSecondaryText)
                        Spacer()
                        Text("↗")
                            .font(.appLabel(.medium))
                            .foregroundStyle(Color.appPrimary)
                    }

                    Text(chapter.title)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(Color.appHeading)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            }
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.appSurface)
                    .shadow(color: Color(red: 0.15, green: 0.1, blue: 0.3).opacity(0.04), radius: 8, x: 0, y: 3)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.appBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func chapterListRow(_ chapter: ChapterItem) -> some View {
        Button {
            initialWorkspaceTab = .notes
            selectedChapter = chapter
        } label: {
            HStack(spacing: 14) {
                Text(String(format: "%02d", chapter.number))
                    .font(.appLabel(.bold))
                    .foregroundStyle(Color.appPrimary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.appPrimaryTint))

                VStack(alignment: .leading, spacing: 2) {
                    Text(chapter.title)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(Color.appHeading)
                    Text((chapter.topics.isEmpty ? "" : "\(chapter.topics.count) topics · ")
                         + "\(store.notes(forChapter: chapter.id).count) notes · \(store.flashcards(forChapter: chapter.id).count) cards")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.appSecondaryText)
                }
                Spacer()
                Text("↗")
                    .font(.appBody(.semibold))
                    .foregroundStyle(Color.appPrimary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .surfaceCard(14)
        }
        .buttonStyle(.plain)
    }


}

struct ChapterIllustrationHeader: View {
    let kind: ChapterIllustrationKind
    let chapterNumber: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            switch kind {
            case .india:
                ZStack {
                    Color.appPrimaryTint
                    Image("ChapterIndiaBg")
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                    Image("ChapterIndiaRear")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.62)
                        .offset(x: -w * 0.24, y: h * 0.06)
                    Image("ChapterIndiaFlag")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.56)
                        .offset(x: -w * 0.12, y: -h * 0.05)
                    Image("ChapterIndiaBearer")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.62)
                        .offset(x: -w * 0.11, y: h * 0.06)
                    Image("ChapterIndiaMid")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.62)
                        .offset(x: w * 0.02, y: h * 0.06)
                    Image("ChapterIndiaGandhi")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.65)
                        .offset(x: w * 0.18, y: h * 0.06)
                }
            case .europe:
                ZStack {
                    Color(red: 0.914, green: 0.945, blue: 1.0)
                    Image("ChapterEuropeBg")
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                    Image("ChapterEuropeTown")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.65)
                        .offset(x: -w * 0.12, y: -h * 0.02)
                    Image("ChapterEuropeLaurel")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.32)
                        .offset(x: -w * 0.34, y: h * 0.20)
                    Image("ChapterEuropeFlag")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.62)
                        .offset(x: w * 0.28, y: -h * 0.02)
                    Image("ChapterEuropePerson")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.58)
                        .offset(x: w * 0.18, y: h * 0.12)
                    Image("ChapterEuropeBanner")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.14)
                        .offset(x: -w * 0.11, y: h * 0.36)
                }
            case .globalWorld:
                ZStack {
                    Color(red: 0.906, green: 0.957, blue: 0.933)
                    Image("ChapterGlobalWorld")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.96)
                }
            case .industrialisation:
                ZStack {
                    Color(red: 0.996, green: 0.941, blue: 0.898)
                    Image("ChapterIndustrialisation")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.96)
                }
            case .printCulture:
                ZStack {
                    Color(red: 0.945, green: 0.922, blue: 0.988)
                    Image("ChapterPrintCulture")
                        .resizable()
                        .scaledToFit()
                        .frame(height: h * 0.96)
                }
            case .generic:
                ZStack {
                    Color.appPrimaryTint
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(Color.appPrimary.opacity(0.45))
                }
            }
        }
    }
}
