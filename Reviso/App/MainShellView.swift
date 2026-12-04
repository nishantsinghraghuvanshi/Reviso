import SwiftUI

struct MainShellView: View {
    var body: some View {
        TabView {
            Tab("Dashboard", systemImage: "house") {
                NavigationStack {
                    DashboardView()
                }
            }

            Tab("Library", systemImage: "books.vertical") {
                NavigationStack {
                    LibraryView()
                }
            }

            Tab("Practice", systemImage: "rectangle.on.rectangle") {
                NavigationStack {
                    PracticeView()
                }
            }

            Tab("Buddy", systemImage: "waveform") {
                NavigationStack {
                    BuddyView()
                }
            }
        }
    }
}
