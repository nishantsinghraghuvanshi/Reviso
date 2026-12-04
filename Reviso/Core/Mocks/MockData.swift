enum MockData {
    static let subjects = [
        SubjectItem(
            title: "Biology",
            books: [
                BookItem(
                    title: "Introduction to Biology",
                    chapters: [
                        ChapterItem(
                            title: "Cells",
                            notes: "The cell is the basic unit of life.",
                            flashcards: [
                                FlashcardItem(question: "What is the basic unit of life?", answer: "The cell.")
                            ]
                        )
                    ]
                )
            ]
        )
    ]
}
