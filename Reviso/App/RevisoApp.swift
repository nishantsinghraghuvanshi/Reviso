import SwiftUI

@main
struct RevisoApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootCoordinatorView()
                .environment(store)
        }
    }
}
