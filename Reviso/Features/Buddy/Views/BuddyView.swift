import SwiftUI

struct BuddyView: View {
    var body: some View {
        EmptyStateView(
            title: "Buddy",
            systemImage: "waveform",
            description: "Voice commands are coming soon."
        )
        .navigationTitle("Buddy")
    }
}
