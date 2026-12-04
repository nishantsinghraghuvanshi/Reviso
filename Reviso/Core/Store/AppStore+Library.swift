extension AppStore {
    func replaceSubjects(with subjects: [SubjectItem]) throws {
        try saveSubjects(subjects)
    }

    func chapter(id: ChapterItem.ID) -> ChapterItem? {
        guard let index = chapterIndex(id: id) else { return nil }
        return subjects[index.subject].books[index.book].chapters[index.chapter]
    }

    func updateChapter(id: ChapterItem.ID, _ update: (inout ChapterItem) -> Void) throws -> Bool {
        guard let index = chapterIndex(id: id) else { return false }
        var updatedSubjects = subjects
        update(&updatedSubjects[index.subject].books[index.book].chapters[index.chapter])
        try replaceSubjects(with: updatedSubjects)
        return true
    }

    private func chapterIndex(id: ChapterItem.ID) -> (subject: Int, book: Int, chapter: Int)? {
        for subject in subjects.indices {
            for book in subjects[subject].books.indices {
                let chapters = subjects[subject].books[book].chapters
                if let chapter = chapters.firstIndex(where: { $0.id == id }) {
                    return (subject, book, chapter)
                }
            }
        }
        return nil
    }
}
