import Foundation
import SwiftUI

extension AppStore {


    var firstName: String {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.split(separator: " ").first.map(String.init) ?? "Student"
    }

    var activeSubjects: [SubjectItem] {
        let catalog = SubjectCatalogue.allAvailableSubjects(for: studentClass, stream: selectedStream)
        return catalog.filter { selectedSubjectIDs.contains($0.id) }
    }

    var availableAddSubjects: [SubjectItem] {
        let catalog = SubjectCatalogue.allAvailableSubjects(for: studentClass, stream: selectedStream)
        return catalog.filter { !selectedSubjectIDs.contains($0.id) }
    }

    var topicsRevisedCount: Int {
        studiedTopics.count
    }

    var activeStreakDays: Int {
        studiedTopics.isEmpty ? 0 : 1
    }

    var overallRecallScore: Int {
        guard !studiedTopics.isEmpty else { return 0 }
        let total = studiedTopics.reduce(0) { $0 + $1.recallScore }
        return Int(round(Double(total) / Double(studiedTopics.count)))
    }

    var averageMinutesPerDay: Int {
        let activeDays = weeklyMinutes.filter { $0.minutes > 0 }
        guard !activeDays.isEmpty else { return 0 }
        let sum = activeDays.reduce(0) { $0 + $1.minutes }
        return Int(round(Double(sum) / Double(activeDays.count)))
    }


    func registerAccount(email: String, password: String) -> AuthResult {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isValidEmail(normalizedEmail) else {
            return .failure("Please enter a valid email address.")
        }
        guard password.count >= 6 else {
            return .failure("Password must be at least 6 characters.")
        }
        if accounts.contains(where: { $0.email.caseInsensitiveCompare(normalizedEmail) == .orderedSame }) {
            return .failure("An account with this email already exists. Please sign in instead.")
        }

        let newAccount = RegisteredAccount(email: normalizedEmail, password: password)
        accounts.append(newAccount)
        currentEmail = normalizedEmail
        loadProfile(from: newAccount)
        resetStudyData()
        hasOnboarded = false
        isSignedIn = true
        return .success(needsSetup: true)
    }

    func signInWithEmail(email: String, password: String) -> AuthResult {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isValidEmail(normalizedEmail) else {
            return .failure("Please enter a valid email address.")
        }
        guard !password.isEmpty else {
            return .failure("Please enter your password.")
        }
        guard let account = accounts.first(where: { $0.email.caseInsensitiveCompare(normalizedEmail) == .orderedSame }) else {
            return .failure("No account found for this email. Please create an account first.")
        }
        guard account.password == password else {
            return .failure("Incorrect password. Please try again.")
        }

        currentEmail = account.email
        loadProfile(from: account)
        selectedTab = .home
        hasOnboarded = account.hasCompletedSetup
        isSignedIn = true
        return .success(needsSetup: !account.hasCompletedSetup)
    }

    func completeOnboarding(
        fullName: String,
        studentClass: StudentClass,
        stream: AcademicStream?,
        subjectIDs: Set<String>,
        mathTier: MathCourseTier?
    ) {
        self.fullName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.studentClass = studentClass
        self.selectedStream = studentClass.requiresStream ? stream : nil
        self.selectedSubjectIDs = subjectIDs
        self.mathCourseTier = mathTier
        resetStudyData()
        self.selectedTab = .home
        self.hasOnboarded = true
        syncCurrentAccount(completedSetup: true)
    }

    func addSubjects(_ ids: Set<String>) {
        selectedSubjectIDs.formUnion(ids)
        syncCurrentAccount(completedSetup: true)
    }

    func updateProfile(
        fullName: String,
        newClass: StudentClass,
        avatar: StudentAvatar,
        photoData: Data?
    ) {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            self.fullName = trimmed
        }
        self.selectedAvatar = avatar
        self.customPhotoData = photoData

        if newClass != self.studentClass {
            self.studentClass = newClass
            if newClass.requiresStream {
                self.selectedStream = .science
                self.selectedSubjectIDs = ["sci_physics", "sci_chemistry", "sci_mathematics"]
            } else if !newClass.hasSubjects {
                self.selectedStream = nil
                self.selectedSubjectIDs = []
            } else {
                self.selectedStream = nil
                self.selectedSubjectIDs = ["low_social_science"]
            }
            self.mathCourseTier = nil
            resetStudyData()
        }
        syncCurrentAccount(completedSetup: true)
    }

    func signOut() {
        isSignedIn = false
        hasOnboarded = false
        selectedTab = .home
    }


}
