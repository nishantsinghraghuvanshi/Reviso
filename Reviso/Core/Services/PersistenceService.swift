import Foundation

struct PersistenceService {
    private enum Key {
        static let subjects = "reviso.subjects"
        static let user = "reviso.user"
    }

    let defaults: UserDefaults

    func loadSubjects() -> [SubjectItem] {
        load([SubjectItem].self, forKey: Key.subjects) ?? []
    }

    func saveSubjects(_ subjects: [SubjectItem]) throws {
        try save(subjects, forKey: Key.subjects)
    }

    func loadUser() -> User? {
        load(User.self, forKey: Key.user)
    }

    func saveUser(_ user: User?) throws {
        if let user {
            try save(user, forKey: Key.user)
        } else {
            defaults.removeObject(forKey: Key.user)
        }
    }

    private func load<Value: Decodable>(_ type: Value.Type, forKey key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func save<Value: Encodable>(_ value: Value, forKey key: String) throws {
        let data = try JSONEncoder().encode(value)
        defaults.set(data, forKey: key)
    }
}
