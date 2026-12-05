import SwiftUI

struct SubjectMaterialsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    let subjectID: String
    let subjectName: String
    let kind: ChapterWorkspaceTab
    @State private var selectedNote: StudyNoteDocument?
    @State private var selectedMap: MindMapDocument?
    @State private var flashcardSession: SubjectFlashcardSession?
    @State private var expandedDeckIDs: Set<String> = []

    private var sections: [SubjectChapterMaterials] {
        store.materialSections(forSubjectID: subjectID).filter { $0.count(for: kind) > 0 }
    }

    private var emptyTitle: String {
        switch kind {
        case .notes: "No uploaded notes yet"
        case .mindMaps: "No saved mind maps yet"
        case .flashcards: "No saved flashcards yet"
        }
    }

    private var emptyDescription: String {
        switch kind {
        case .notes: "Upload notes into a chapter to see all your \(subjectName) notes here, grouped by chapter."
        case .mindMaps: "Create a mind map from uploaded chapter material to see your \(subjectName) mind maps here."
        case .flashcards: "Create flashcards from uploaded chapter material to see your \(subjectName) cards here."
        }
    }

    private var itemCount: Int { sections.reduce(0) { $0 + $1.count(for: kind) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                RevisoBackButton(label: "Back to library") { dismiss() }

                VStack(alignment: .leading, spacing: 5) {
                        Text(kind.rawValue)
                            .font(.appTitle(.bold)).foregroundStyle(Color.appHeading)
                        Text("\(subjectName) · All chapters")
                            .font(.system(size: 14)).foregroundStyle(Color.appSecondaryText)
                }

                if sections.isEmpty {
                    ContentUnavailableView {
                        Label(emptyTitle, systemImage: "doc.badge.plus")
                    } description: {
                        Text(emptyDescription)
                    } actions: {
                        Button("Back to chapters") { dismiss() }
                            .buttonStyle(.borderedProminent).tint(Color.appPrimaryDeep)
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(sections) { section in chapterSection(section) }
                    }
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.appBackground.ignoresSafeArea())
        .accessibilityIdentifier("subject-materials-collection")
        .onAppear {
            // Open the first deck so the screen is never just a list of closed headers.
            if kind == .flashcards, expandedDeckIDs.isEmpty, let first = sections.first {
                expandedDeckIDs.insert(first.chapter.id)
            }
        }
        .sheet(item: $selectedNote) { note in
            NoteDocumentReaderSheet(document: note) { store.deleteNote(id: note.id) }
        }
        .navigationDestination(item: $selectedMap) { map in
            if let section = sections.first(where: { $0.chapter.id == map.chapterID }) {
                MindMapWorkspaceView(mindMap: map, subjectName: subjectName, bookDiscipline: section.book.disciplineTitle,
                                     chapter: section.chapter, skipReviewScreen: true)
                    .navigationBarHidden(true)
            }
        }
        .navigationDestination(item: $flashcardSession) { session in
            FlashcardPracticeView(subjectName: subjectName, subjectID: subjectID, chapter: session.chapter, cards: session.cards)
                .navigationBarHidden(true)
        }
    }

    private func isDeckExpanded(_ section: SubjectChapterMaterials) -> Bool {
        expandedDeckIDs.contains(section.chapter.id)
    }

    private func chapterSection(_ section: SubjectChapterMaterials) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                guard kind == .flashcards else { return }
                withAnimation(.snappy(duration: 0.25)) {
                    if expandedDeckIDs.contains(section.chapter.id) { expandedDeckIDs.remove(section.chapter.id) }
                    else { expandedDeckIDs.insert(section.chapter.id) }
                }
            } label: {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Chapter \(section.chapter.number) · \(section.chapter.title)")
                            .font(.appHeading(.bold)).foregroundStyle(Color.appHeading)
                            .multilineTextAlignment(.leading)
                        Text(kind == .flashcards
                             ? "\(section.book.bookTitle) · \(section.flashcards.count) \(section.flashcards.count == 1 ? "card" : "cards")"
                             : section.book.bookTitle)
                            .font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                    }
                    Spacer(minLength: 12)
                    if kind == .flashcards {
                        Image(systemName: "chevron.down")
                            .font(.appBody(.semibold))
                            .foregroundStyle(Color.appPrimaryDeep)
                            .rotationEffect(.degrees(isDeckExpanded(section) ? 180 : 0))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.appPrimaryTint))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(kind != .flashcards)
            .accessibilityHint(kind == .flashcards ? (isDeckExpanded(section) ? "Collapse deck" : "Expand deck") : "")
            .accessibilityIdentifier("subject-material-chapter-\(section.chapter.id)")

                switch kind {
                case .notes:
                    ForEach(section.notes) { note in
                        materialRow(title: note.title, subtitle: note.pageSummary, icon: "doc.text") { selectedNote = note }
                            .accessibilityIdentifier("subject-material-note-\(note.id)")
                    }
                case .mindMaps:
                    ForEach(section.mindMaps) { map in
                        materialRow(title: map.title, subtitle: map.sourceDocumentName, icon: "point.3.connected.trianglepath.dotted") { selectedMap = map }
                            .accessibilityIdentifier("subject-material-map-\(map.id)")
                    }
                case .flashcards:
                    if isDeckExpanded(section) {
                        Button {
                            flashcardSession = SubjectFlashcardSession(chapter: section.chapter, cards: section.flashcards)
                        } label: {
                            Label("Practice deck", systemImage: "play.circle")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.appPrimaryDeep)
                                .padding(.horizontal, 16)
                                .frame(height: 38)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryTint))
                        }
                        .buttonStyle(.plain)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 290, maximum: 360), spacing: 20)],
                                  alignment: .leading, spacing: 20) {
                            ForEach(Array(section.flashcards.enumerated()), id: \.element.id) { index, card in
                                Button {
                                    let cards = [card] + section.flashcards.filter { $0.id != card.id }
                                    flashcardSession = SubjectFlashcardSession(chapter: section.chapter, cards: cards)
                                } label: {
                                    FlashcardTileView(card: card, number: index + 1)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("subject-material-card-\(card.id)")
                            }
                        }
                    }
                }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(20)
    }

    private func materialRow(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Color.appPrimary)
                    .frame(width: 40, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.appBodyLarge(.semibold)).foregroundStyle(Color.appHeading)
                        .multilineTextAlignment(.leading)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Color.appSecondaryText)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.appCaption(.bold)).foregroundStyle(Color.appPrimary)
            }
            .padding(12)
            .background(Color.appSurfaceSecondary, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SubjectFlashcardSession: Identifiable, Hashable {
    let id = UUID()
    let chapter: ChapterItem
    let cards: [FlashcardItem]
}
