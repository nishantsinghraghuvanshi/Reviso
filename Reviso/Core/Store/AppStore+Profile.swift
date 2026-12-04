extension AppStore {
    func updateProfile(_ user: User) throws {
        try saveUser(user)
    }

    func clearProfile() throws {
        try saveUser(nil)
    }
}
