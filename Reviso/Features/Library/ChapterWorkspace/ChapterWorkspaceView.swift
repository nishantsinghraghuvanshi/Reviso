import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ChapterWorkspaceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    let chapter: ChapterItem
    let book: BookItem
    let subjectName: String
    let initialTab: ChapterWorkspaceTab

    @State private var selectedTab: ChapterWorkspaceTab = .notes
    @State private var showUploadModal = false
    @State private var showGenerateFlashcards = false
    @State private var isGeneratingMindMap = false
    @State private var generationError: String?
    @State private var editingFlashcard: FlashcardItem?
    @State private var selectedNoteToRead: StudyNoteDocument?
    @State private var activeMindMap: MindMapDocument?
    @State private var practiceFlashcardSession = false
    @State private var focusedTopicCard: (title: String, summary: String)? = nil

    private var chapterNotes: [StudyNoteDocument] {
        store.notes(forChapter: chapter.id)
    }

    private var chapterMindMaps: [MindMapDocument] {
        store.mindMaps(forChapter: chapter.id)
    }

    private var chapterFlashcards: [FlashcardItem] {
        store.flashcards(forChapter: chapter.id)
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
                    VStack(alignment: .leading, spacing: 16) {
                        RevisoBackButton(label: "Back to chapters") {
                            dismiss()
                        }
                        .padding(.top, 20)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(chapter.title)
                                .font(.appTitle(.bold))
                                .foregroundStyle(Color.appHeading)

                            Text(book.bookTitle)
                                .font(.system(size: 14))
                                .foregroundStyle(Color.appSecondaryText)
                        }

                        // Workspace Sub-Tabs (Notes / Mind Maps / Flashcards)
                        HStack(spacing: 8) {
                            ForEach(ChapterWorkspaceTab.allCases) { tab in
                                let isActive = selectedTab == tab
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        selectedTab = tab
                                    }
                                } label: {
                                    Text(tab.rawValue)
                                        .font(.system(size: 13.5, weight: isActive ? .semibold : .medium))
                                        .foregroundStyle(isActive ? Color.appPrimary : Color.appBody)
                                        .padding(.horizontal, 26)
                                        .frame(height: 40)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(isActive ? Color.appPrimaryTint : Color.clear)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 6)

                        Divider().overlay(Color.appBorder)

                        switch selectedTab {
                        case .notes:
                            notesTabView
                        case .mindMaps:
                            mindMapsTabView
                        case .flashcards:
                            flashcardsTabView
                        }
                    }
                    .frame(width: contentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                }
            }

            if showUploadModal {
                UploadMaterialModalView(
                    chapter: chapter,
                    subjectName: subjectName,
                    isPresented: $showUploadModal
                )
                .zIndex(10)
            }

            if showGenerateFlashcards {
                GenerateFlashcardsModalView(
                    chapter: chapter,
                    subjectName: subjectName,
                    studentClass: store.studentClass,
                    savedNotesCount: chapterNotes.count,
                    isPresented: $showGenerateFlashcards
                )
                .zIndex(11)
            }
        }
        .alert("Study material needed", isPresented: Binding(get: { generationError != nil }, set: { if !$0 { generationError = nil } })) {
            Button("OK") { generationError = nil }
        } message: { Text(generationError ?? "") }
        .onAppear {
            selectedTab = store.voiceTargetWorkspaceTab ?? initialTab
            voice.screenContext = .chapterWorkspace(chapterTitle: chapter.title, tab: selectedTab)
        }
        .onChange(of: store.voiceNavigationNonce) { _, _ in
            if let tab = store.voiceTargetWorkspaceTab {
                selectedTab = tab
            }
        }
        .onChange(of: selectedTab) { _, tab in
            voice.screenContext = .chapterWorkspace(chapterTitle: chapter.title, tab: tab)
        }
        .onChange(of: store.voiceBackNonce) { _, _ in
            dismiss()
        }
        .onChange(of: voice.latestCommand) { _, envelope in
            guard let envelope else { return }
            switch envelope.action {
            case .selectWorkspaceTab(let tab):
                selectedTab = tab
            case .focusTopicContent(let title, let summary):
                selectedTab = .notes
                focusedTopicCard = (title, summary)
            case .readNotesSummary:
                if let note = chapterNotes.first {
                    let body = note.sections.prefix(2).map { "\($0.heading). \($0.body)" }.joined(separator: " ")
                    voice.speak(body.isEmpty ? note.extractedText : body)
                } else {
                    voice.speak(UploadedStudyContent.importMessage)
                }
            case .generateFlashcardsQuick:
                selectedTab = .flashcards
                if chapterNotes.isEmpty { showUploadModal = true } else { showGenerateFlashcards = true }
            case .markTopicCompleted:
                let subject = SubjectItem(id: book.subjectID, name: subjectName, subtitleSummary: "", iconAssetName: "SubjectBookIcon")
                store.recordPracticeCompletion(
                    subject: subject,
                    chapter: chapter,
                    modeLabel: "Topic Revision",
                    recallScore: 90,
                    minutesSpent: 0   // marking a topic done is not study time
                )
            case .closeSession:
                dismiss()
            default:
                break
            }
        }
        .sheet(item: $selectedNoteToRead) { doc in
            NoteDocumentReaderSheet(document: doc) {
                store.deleteNote(id: doc.id)
            }
        }
        .sheet(item: $editingFlashcard) { card in
            EditFlashcardSheet(card: card) { updated in
                store.updateFlashcard(updated)
            }
        }
        .navigationDestination(item: $activeMindMap) { map in
            MindMapWorkspaceView(
                mindMap: map,
                subjectName: subjectName,
                bookDiscipline: book.disciplineTitle,
                chapter: chapter,
                skipReviewScreen: true
            )
            .navigationBarHidden(true)
        }
        .navigationDestination(isPresented: $practiceFlashcardSession) {
            FlashcardPracticeView(
                subjectName: subjectName,
                subjectID: book.subjectID,
                chapter: chapter,
                cards: chapterFlashcards
            )
            .navigationBarHidden(true)
        }
    }

    // MARK: - Notes Tab

    private var notesTabView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notes")
                        .font(.appHeading(.bold))
                        .foregroundStyle(Color.appHeading)
                    Text(chapterNotes.isEmpty ? "Nothing saved yet" : "\(chapterNotes.count) saved \(chapterNotes.count == 1 ? "document" : "documents")")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.appSecondaryText)
                }
                Spacer()
                if !chapterNotes.isEmpty {
                    Button {
                        showUploadModal = true
                    } label: {
                        Text("Import material")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let focus = focusedTopicCard {
                let conceptSections = chapterNotes.flatMap(\.sections).filter { DocumentTopicExtractor.isGrounded(focus.title, in: $0.heading + " " + $0.body) }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Topic Spotlight · \(focus.title)", systemImage: "sparkles")
                            .font(.appLabel(.bold))
                            .foregroundStyle(Color.appPrimaryDeep)
                        Spacer()
                        Button {
                            focusedTopicCard = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.appSecondaryText)
                        }
                        .buttonStyle(.plain)
                    }

                    Text(focus.summary)
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Color.appHeading)

                    ForEach(conceptSections.prefix(3)) { sec in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sec.heading)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Color.appPrimaryDeep)
                            Text(sec.body)
                                .font(.system(size: 13))
                                .foregroundStyle(Color.appBody)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appSurface))
                    }
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color.appPrimaryTint.opacity(0.65)))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.appPrimary.opacity(0.35), lineWidth: 1))
            }

            if chapterNotes.isEmpty {
                VStack(spacing: 12) {
                    Spacer(minLength: 44)
                    Text("No notes yet")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Text("Import a PDF or photos to keep your notes with this chapter.")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.appSecondaryText)
                    Button {
                        showUploadModal = true
                    } label: {
                        Text("Import material")
                            .font(.appBody(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                    Spacer(minLength: 44)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .surfaceCard(20)
            } else {
                VStack(spacing: 12) {
                    ForEach(chapterNotes) { doc in
                        HStack(spacing: 14) {
                            Button {
                                selectedNoteToRead = doc
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color.appPrimaryTint)
                                            .frame(width: 44, height: 44)
                                        Image(systemName: doc.sourceType == "PDF" ? "doc.richtext" : (doc.sourceType == "Photos" || doc.sourceType == "Camera" ? "doc.viewfinder" : "doc.text"))
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(Color.appPrimaryDeep)
                                    }

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(doc.title)
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(Color.appHeading)
                                            .lineLimit(1)

                                        HStack(spacing: 8) {
                                            Text(doc.pageSummary)
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(Color.appSecondaryText)

                                            if !doc.generatedBy.isEmpty {
                                                Label(doc.generatedBy, systemImage: "apple.intelligence")
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(Color.appPrimaryDeep)
                                                    .padding(.horizontal, 8)
                                                    .frame(height: 22)
                                                    .background(Capsule().fill(Color.appPrimaryTint))
                                            }
                                        }
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.appLabel(.bold))
                                        .foregroundStyle(Color.appPrimary)
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.deleteNote(id: doc.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.appLabel(.semibold))
                                    .foregroundStyle(Color.appDestructive)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Color.appBackground))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(18)
                        .surfaceCard(18)
                    }
                }
            }
        }
    }

    // MARK: - Mind Maps Tab

    private var mindMapsTabView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mind Maps")
                        .font(.appHeading(.bold))
                        .foregroundStyle(Color.appHeading)
                    Text(chapterMindMaps.isEmpty ? "Nothing saved yet" : "\(chapterMindMaps.count) saved \(chapterMindMaps.count == 1 ? "map" : "maps")")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.appSecondaryText)
                }
                Spacer()
                Button {
                    createAIMindMap()
                } label: {
                    HStack(spacing: 6) {
                        if isGeneratingMindMap {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(.white)
                        } else {
                            Image(systemName: "apple.intelligence")
                                .font(.system(size: 12))
                        }
                        Text(isGeneratingMindMap ? "Generating..." : "+ New Mind Map")
                    }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                }
                .buttonStyle(.plain)
                .disabled(isGeneratingMindMap || chapterNotes.isEmpty)
            }

            if chapterMindMaps.isEmpty {
                VStack(spacing: 12) {
                    Spacer(minLength: 40)
                    Text("No mind maps yet")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Text(chapterNotes.isEmpty ? UploadedStudyContent.importMessage : "Create a map of the major ideas in your uploaded material.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.appSecondaryText)
                        .multilineTextAlignment(.center)
                    Button {
                        createAIMindMap()
                    } label: {
                        HStack(spacing: 8) {
                            if isGeneratingMindMap {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(.white)
                            }
                            Text(isGeneratingMindMap ? "Generating..." : "Create Mind Map")
                        }
                        .font(.appBody(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                    }
                    .buttonStyle(.plain)
                    .disabled(isGeneratingMindMap || chapterNotes.isEmpty)
                    Spacer(minLength: 40)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .surfaceCard(20)
            } else {
                VStack(spacing: 0) {
                    ForEach(chapterMindMaps) { map in
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.appPrimaryTint)
                                    .frame(width: 44, height: 44)
                                Image(systemName: "point.3.connected.trianglepath.dotted")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(Color.appPrimaryDeep)
                            }

                            Text(map.title)
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(Color.appHeading)

                            Spacer()

                            Button {
                                activeMindMap = map
                            } label: {
                                Text("Open Mind Map")
                                    .font(.appLabel(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .frame(height: 38)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(18)
                        if map.id != chapterMindMaps.last?.id {
                            Divider().overlay(Color.appBorder)
                        }
                    }
                }
                .surfaceCard(20)
            }
        }
    }

    // MARK: - Flashcards Tab (4:3075)

    private var flashcardsTabView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Flashcards")
                    .font(.appHeading(.bold))
                    .foregroundStyle(Color.appHeading)

                Spacer()

                if !chapterFlashcards.isEmpty {
                    Button {
                        practiceFlashcardSession = true
                    } label: {
                        Text("Practice Deck")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.appPrimaryDeep)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryTint))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if chapterNotes.isEmpty { showUploadModal = true } else { showGenerateFlashcards = true }
                } label: {
                    Text("+ Generate Flashcards")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                }
                .buttonStyle(.plain)
            }

            if chapterFlashcards.isEmpty {
                VStack(spacing: 12) {
                    Spacer(minLength: 40)
                    Text("No flashcards yet")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.appHeading)
                    Text(chapterNotes.isEmpty ? UploadedStudyContent.importMessage : "Create flashcards only from your imported chapter material.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.appSecondaryText)
                    Button {
                        if chapterNotes.isEmpty { showUploadModal = true } else { showGenerateFlashcards = true }
                    } label: {
                        Text("Generate flashcards")
                            .font(.appBody(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .frame(height: 42)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 40)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .surfaceCard(20)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 290, maximum: 360), spacing: 20)],
                    alignment: .leading,
                    spacing: 20
                ) {
                    ForEach(Array(chapterFlashcards.enumerated()), id: \.element.id) { index, card in
                        flashcardGridItem(card: card, number: index + 1)
                    }
                }
            }
        }
    }

    private func flashcardGridItem(card: FlashcardItem, number: Int) -> some View {
        FlashcardTileView(
            card: card,
            number: number,
            onEdit: { editingFlashcard = card },
            onDelete: { store.deleteFlashcard(id: card.id) }
        )
    }

    private func createAIMindMap() {
        guard let source = chapterNotes.first else { generationError = UploadedStudyContent.importMessage; return }
        isGeneratingMindMap = true
        Task {
            defer { isGeneratingMindMap = false }
            do {
                let result = try await AppleIntelligenceService.generateMindMap(for: chapter, subjectName: subjectName,
                    sourceTitle: source.title, notesText: source.extractedText)
                var map = result.map
                map.sourceDocumentID = source.id
                store.saveMindMap(map)
                activeMindMap = map
            } catch { generationError = error.localizedDescription }
        }

    }
}

// MARK: - Upload Material Modal (PDF / Camera Scan / Photos OCR / Paste Notes)

// MARK: - Generate Flashcards Popup (4:4479 + Apple Intelligence)

// MARK: - Supporting Sheets

