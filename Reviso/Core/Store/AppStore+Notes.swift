extension AppStore {
    func note(for chapterID: ChapterItem.ID) -> StudyNoteDocument? {
        chapter(id: chapterID).map { StudyNoteDocument(chapterID: chapterID, text: $0.notes) }
    }

    func saveNote(_ document: StudyNoteDocument) throws -> Bool {
        try updateChapter(id: document.chapterID) { $0.notes = document.text }
    }
}
