import SwiftUI

struct RootCoordinatorView: View {
    @State private var router = AppRouter()

    var body: some View {
        MainShellView(router: router)
    }
}
