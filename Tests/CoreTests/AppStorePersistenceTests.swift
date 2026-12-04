import Foundation
import Testing
@testable import Reviso

@MainActor
struct AppStorePersistenceTests {
    @Test
    func loadsExistingLibraryAndSavesChapterEdits() throws {
        let suiteName = "RevisoTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let chapterID = try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000003"))
        let existingJSON = """
        [{
          "id": "00000000-0000-4000-8000-000000000001",
          "title": "Biology",
          "books": [{
            "id": "00000000-0000-4000-8000-000000000002",
            "title": "Introduction to Biology",
            "chapters": [{
              "id": "\(chapterID.uuidString)",
              "title": "Cells",
              "notes": "Existing note",
              "flashcards": [{
                "id": "00000000-0000-4000-8000-000000000004",
                "question": "Existing question",
                "answer": "Existing answer"
              }]
            }]
          }]
        }]
        """
        defaults.set(Data(existingJSON.utf8), forKey: "reviso.subjects")

        let store = AppStore(defaults: defaults)
        #expect(store.subjects.first?.title == "Biology")
        #expect(store.note(for: chapterID)?.text == "Existing note")
        #expect(store.flashcards(for: chapterID).first?.answer == "Existing answer")

        let note = StudyNoteDocument(chapterID: chapterID, text: "Updated note")
        let flashcard = FlashcardItem(question: "Updated question", answer: "Updated answer")
        let didSaveNote = try store.saveNote(note)
        let didSaveFlashcards = try store.replaceFlashcards([flashcard], for: chapterID)
        #expect(didSaveNote)
        #expect(didSaveFlashcards)

        let reloaded = AppStore(defaults: defaults)
        #expect(reloaded.chapter(id: chapterID)?.title == "Cells")
        #expect(reloaded.note(for: chapterID) == note)
        #expect(reloaded.flashcards(for: chapterID) == [flashcard])
    }
}
