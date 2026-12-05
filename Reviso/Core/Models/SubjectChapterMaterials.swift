import Foundation

struct SubjectChapterMaterials: Identifiable {
    let book: BookItem
    let chapter: ChapterItem
    let notes: [StudyNoteDocument]
    let mindMaps: [MindMapDocument]
    let flashcards: [FlashcardItem]

    var id: String { chapter.id }

    func count(for kind: ChapterWorkspaceTab) -> Int {
        switch kind {
        case .notes: notes.count
        case .mindMaps: mindMaps.count
        case .flashcards: flashcards.count
        }
    }
}

extension AppStore {
    /// A subject can span several books. Keep each item's original chapter and source checks.
    func materialSections(forSubjectID id: String) -> [SubjectChapterMaterials] {
        guard let subject = SubjectCatalogue.allAvailableSubjects(for: studentClass, stream: selectedStream)
            .first(where: { $0.id == id }) else { return [] }
        return books(for: subject).flatMap { book in
            book.chapters.compactMap { chapter in
                let section = SubjectChapterMaterials(book: book, chapter: chapter,
                    notes: notes(forChapter: chapter.id), mindMaps: mindMaps(forChapter: chapter.id),
                    flashcards: flashcards(forChapter: chapter.id))
                return section.notes.isEmpty && section.mindMaps.isEmpty && section.flashcards.isEmpty ? nil : section
            }
        }
    }
}
