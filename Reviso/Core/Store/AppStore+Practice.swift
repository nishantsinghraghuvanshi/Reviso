extension AppStore {
    func flashcards(for chapterID: ChapterItem.ID) -> [FlashcardItem] {
        chapter(id: chapterID)?.flashcards ?? []
    }

    func replaceFlashcards(_ flashcards: [FlashcardItem], for chapterID: ChapterItem.ID) throws -> Bool {
        try updateChapter(id: chapterID) { $0.flashcards = flashcards }
    }
}
