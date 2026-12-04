import Foundation
import Observation

@MainActor
@Observable
final class AppStore {
    private static let storageKey = "reviso.subjects"
    private let defaults: UserDefaults

    private(set) var subjects: [SubjectItem]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        subjects = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([SubjectItem].self, from: $0) } ?? []
    }

    func replaceSubjects(with subjects: [SubjectItem]) throws {
        let data = try JSONEncoder().encode(subjects)
        defaults.set(data, forKey: Self.storageKey)
        self.subjects = subjects
    }
}
