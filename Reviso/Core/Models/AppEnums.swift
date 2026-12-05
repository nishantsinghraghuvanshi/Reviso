import Foundation
import SwiftUI

enum StudentClass: Int, CaseIterable, Identifiable, Codable {
    case class9 = 9
    case class10 = 10
    case class11 = 11
    case class12 = 12
    /// Anyone outside Classes 9–12: a profile with no catalogue subjects. Raw value 0 keeps saved data decodable.
    case others = 0

    var id: Int { rawValue }
    var shortLabel: String { self == .others ? "Others" : "\(rawValue)" }
    var fullLabel: String { self == .others ? "Others" : "Class \(rawValue)" }
    var requiresStream: Bool { rawValue >= 11 }
    var hasSubjects: Bool { self != .others }
}

enum AcademicStream: String, CaseIterable, Identifiable, Codable {
    case science
    case commerce
    case humanities

    var id: String { rawValue }

    var upperTitle: String {
        switch self {
        case .science: "SCIENCE"
        case .commerce: "COMMERCE"
        case .humanities: "HUMANITIES"
        }
    }

    var title: String {
        switch self {
        case .science: "Science"
        case .commerce: "Commerce"
        case .humanities: "Humanities"
        }
    }

    var description: String {
        switch self {
        case .science: "Explore physics, chemistry, mathematics and biology."
        case .commerce: "Explore accounting, business and economics."
        case .humanities: "Explore history, politics and society."
        }
    }

    var iconName: String {
        switch self {
        case .science: "SubjectAtomIcon"
        case .commerce: "SubjectCalculatorIcon"
        case .humanities: "SubjectGlobeIcon"
        }
    }
}

enum SciencePreset: String, CaseIterable, Identifiable {
    case pcm = "PCM"
    case pcb = "PCB"
    case pcmb = "PCMB"

    var id: String { rawValue }

    var subjectIDs: Set<String> {
        switch self {
        case .pcm: ["sci_physics", "sci_chemistry", "sci_mathematics", "sci_english"]
        case .pcb: ["sci_physics", "sci_chemistry", "sci_biology", "sci_english"]
        case .pcmb: ["sci_physics", "sci_chemistry", "sci_mathematics", "sci_biology", "sci_english"]
        }
    }
}

enum MathCourseTier: String, CaseIterable, Identifiable, Codable {
    case basic = "Mathematics Basic"
    case standard = "Mathematics Standard"

    var id: String { rawValue }
}

enum StudentAvatar: Int, CaseIterable, Identifiable, Codable {
    case purple = 1
    case teal = 2
    case blue = 3
    case rose = 4

    var id: Int { rawValue }
    var assetName: String { "Avatar\(rawValue)" }

    var backgroundColor: Color {
        switch self {
        case .purple: Color(red: 0.937, green: 0.918, blue: 1.0)
        case .teal: Color(red: 0.910, green: 0.980, blue: 0.953)
        case .blue: Color(red: 0.922, green: 0.953, blue: 1.0)
        case .rose: Color(red: 1.0, green: 0.945, blue: 0.953)
        }
    }

    var ringColor: Color {
        switch self {
        case .purple: Color.appPrimary
        case .teal: Color(red: 0.063, green: 0.725, blue: 0.506)
        case .blue: Color(red: 0.231, green: 0.510, blue: 0.965)
        case .rose: Color(red: 0.957, green: 0.247, blue: 0.369)
        }
    }
}

enum MainTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case library = "Library"
    case practice = "Practice"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .home: "house.fill"
        case .library: "book"
        case .practice: "pencil"
        }
    }
}

enum AnalyticsRange: String, CaseIterable, Identifiable {
    case thisWeek = "This Week"
    case thisMonth = "This Month"
    case allTime = "All Time"

    var id: String { rawValue }
}

enum PracticeFormat: String, CaseIterable, Identifiable {
    case flashcards = "Flashcards"
    case quiz = "Quiz"
    case explainIt = "Explain it"
    case mindMap = "Mind Map"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .flashcards: "Flip through cards made from your notes."
        case .quiz: "Multiple-choice questions made from your notes."
        case .explainIt: "Explain the topic aloud or in writing, then see which ideas you covered."
        case .mindMap: "Visualise concept connections"
        }
    }

    var iconName: String {
        switch self {
        case .flashcards: "square.on.square"
        case .quiz: "questionmark.circle"
        case .explainIt: "mic"
        case .mindMap: "point.3.connected.trianglepath.dotted"
        }
    }

    var actionTitle: String {
        switch self {
        case .flashcards: "Flashcards →"
        case .quiz: "Start Questions →"
        case .explainIt: "Start Explain it →"
        case .mindMap: "Start Mind Map →"
        }
    }
}

enum ReviewRating: String, CaseIterable, Identifiable, Codable {
    case again = "Again"
    case hard = "Hard"
    case good = "Good"
    case easy = "Easy"

    var id: String { rawValue }

    /// What the student sees. The stored raw value stays "Good" so saved history still decodes.
    var displayName: String { self == .good ? "Medium" : rawValue }

    var grade: Grade {
        switch self {
        case .again: .again
        case .hard: .hard
        case .good: .good
        case .easy: .easy
        }
    }

    var tintColor: Color {
        switch self {
        case .again: Color("RatingAgainTint")
        case .hard: Color("RatingHardTint")
        case .good: Color("RatingGoodTint")
        case .easy: Color("RatingEasyTint")
        }
    }

    var accentColor: Color {
        switch self {
        case .again: Color.appDestructive
        case .hard: Color("RatingHard")
        case .good: Color("RatingGood")
        case .easy: Color("RatingEasy")
        }
    }
}

enum FlashcardFocus: String, CaseIterable, Identifiable {
    case balanced = "Balanced"
    case keyConcepts = "Key concepts"
    case examFocused = "Exam-focused"

    var id: String { rawValue }
}

enum MaterialImportSource: String, CaseIterable, Identifiable {
    case pdf = "PDF"
    case camera = "Camera"
    case photos = "Photos"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .pdf: "Browse files"
        case .camera: "Scan pages"
        case .photos: "Upload images"
        }
    }

    var iconName: String {
        switch self {
        case .pdf: "doc.text"
        case .camera: "camera"
        case .photos: "photo"
        }
    }
}
