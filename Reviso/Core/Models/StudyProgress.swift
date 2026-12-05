import Foundation
import SwiftUI

struct DayRevisionPoint: Identifiable, Codable {
    let id: String
    let dayLabel: String
    var minutes: Int
}

struct StudiedTopicRecord: Identifiable, Codable, Hashable {
    let id: UUID
    let subjectID: String
    let subjectName: String
    let chapterID: String
    let chapterTitle: String
    let modeLabel: String
    let studiedAt: Date
    let recallScore: Int
    let minutesSpent: Int
    /// Topics covered in the session (older records have none).
    var topicNames: [String]? = nil
}

struct TopicScheduleItem: Identifiable, Codable, Hashable {
    var id: String { "\(chapterID)::\(topicTitle.lowercased())" }
    let chapterID: String
    let subjectID: String
    let subjectName: String
    let chapterTitle: String
    let topicTitle: String
    var repetitions: Int = 0
    var stabilityDays: Double = 1
    var lastRecallScore: Int? = nil
    var lastStudiedAt: Date? = nil
    var nextReviewAt: Date = Date()
}
