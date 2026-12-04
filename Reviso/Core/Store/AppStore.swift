import Foundation
import Observation

@MainActor
@Observable
final class AppStore {
    private let persistence: PersistenceService

    private(set) var user: User?
    private(set) var subjects: [SubjectItem]

    init(defaults: UserDefaults = .standard) {
        let persistence = PersistenceService(defaults: defaults)
        self.persistence = persistence
        user = persistence.loadUser()
        subjects = persistence.loadSubjects()
    }

    func saveUser(_ user: User?) throws {
        try persistence.saveUser(user)
        self.user = user
    }

    func saveSubjects(_ subjects: [SubjectItem]) throws {
        try persistence.saveSubjects(subjects)
        self.subjects = subjects
    }
}
