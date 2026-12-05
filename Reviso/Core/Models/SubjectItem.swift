import Foundation
import SwiftUI

// MARK: - Syllabus & Curriculum Models

struct TopicItem: Identifiable, Hashable, Codable {
    let id: String
    let title: String
}

enum ChapterIllustrationKind: String, Codable, Hashable {
    case india
    case europe
    case globalWorld
    case industrialisation
    case printCulture
    case generic
}

struct ChapterItem: Identifiable, Hashable, Codable {
    let id: String
    let number: Int
    let title: String
    let bookID: String
    let subjectID: String
    let illustration: ChapterIllustrationKind
    let topics: [TopicItem]
}

struct BookItem: Identifiable, Hashable, Codable {
    let id: String
    let subjectID: String
    let badgeLetter: String
    let badgeColorHex: String
    let tintColorHex: String
    let disciplineTitle: String
    let bookTitle: String
    let chapters: [ChapterItem]
}

struct SubjectItem: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let subtitleSummary: String
    let iconAssetName: String
    var hasHindiGlyph: Bool = false
}

// MARK: - Study Material & Spaced-Repetition Models
