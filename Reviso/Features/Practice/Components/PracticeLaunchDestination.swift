import SwiftUI

enum PracticeLaunchDestination: Hashable {
    case flashcards(subject: SubjectItem, chapter: ChapterItem, cards: [FlashcardItem])
    case quiz(subject: SubjectItem, chapter: ChapterItem, questions: [QuizQuestionItem], isOral: Bool)
    case explainIt(subject: SubjectItem, chapter: ChapterItem, prompt: ExplainPromptItem)
    case mindMap(subject: SubjectItem, chapter: ChapterItem, map: MindMapDocument)
}
