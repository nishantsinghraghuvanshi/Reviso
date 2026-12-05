import Foundation
import SwiftUI

// MARK: - Auth Models

struct RegisteredAccount: Codable, Identifiable {
    var id: String { email.lowercased() }
    let email: String
    let password: String
    var fullName: String = ""
    var studentClass: StudentClass = .class10
    var selectedStream: AcademicStream? = nil
    var selectedSubjectIDs: [String] = []
    var mathCourseTier: MathCourseTier? = nil
    var selectedAvatar: StudentAvatar = .purple
    var hasCompletedSetup: Bool = false
}

enum AuthResult {
    case success(needsSetup: Bool)
    case failure(String)
}
