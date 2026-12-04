import Foundation

struct StudyNoteDocument: Codable, Equatable, Sendable {
    var chapterID: ChapterItem.ID
    var text: String
}
