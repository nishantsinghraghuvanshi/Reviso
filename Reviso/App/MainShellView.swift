import SwiftUI

struct MainShellView: View {
    @Bindable var router: AppRouter

    var body: some View {
        TabView(selection: $router.selectedTab) {
            Tab("Dashboard", systemImage: "house", value: AppRouter.Tab.dashboard) {
                NavigationStack {
                    DashboardView()
                }
            }

            Tab("Library", systemImage: "books.vertical", value: AppRouter.Tab.library) {
                NavigationStack {
                    LibraryView()
                }
            }

            Tab("Practice", systemImage: "rectangle.on.rectangle", value: AppRouter.Tab.practice) {
                NavigationStack {
                    PracticeView()
                }
            }

            Tab("Buddy", systemImage: "waveform", value: AppRouter.Tab.buddy) {
                NavigationStack {
                    BuddyView()
                }
            }
        }
    }
}
