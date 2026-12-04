# Data models

| Model | Data |
| --- | --- |
| `User` | Local profile ID and display name |
| `SubjectItem` | ID, title, and books |
| `BookItem` | ID, title, and chapters |
| `ChapterItem` | ID, title, note text, and flashcards |
| `StudyNoteDocument` | A chapter ID and its note text |
| `FlashcardItem` | ID, question, and answer |
| `QuizItem` | ID, question, choices, and the zero-based index of the correct choice |
| `MindMapDocument` | ID, chapter ID, and a tree of titled nodes |
| `ChapterWorkspaceTab` | Notes, flashcards, quiz, and mind map |

The library is stored as JSON in UserDefaults under `reviso.subjects`. Notes and flashcards are stored inside each chapter. The optional local profile uses `reviso.user`. Quiz and mind-map persistence can be defined when those features are integrated.
