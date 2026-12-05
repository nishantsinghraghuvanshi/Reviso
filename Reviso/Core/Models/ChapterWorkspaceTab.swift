import Foundation
import SwiftUI

enum ChapterWorkspaceTab: String, CaseIterable, Identifiable {
    case notes = "Notes"
    case mindMaps = "Mind Maps"
    case flashcards = "Flashcards"

    var id: String { rawValue }
}
