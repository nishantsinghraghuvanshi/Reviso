import SwiftUI

struct LoadingView: View {
    var title: LocalizedStringKey = "Loading…"

    var body: some View {
        ProgressView(title)
            .font(AppTypography.body)
    }
}
