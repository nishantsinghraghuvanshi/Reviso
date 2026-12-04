import SwiftUI

struct CommonModal<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            Text(title)
                .font(AppTypography.title)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(AppSpacing.large)
    }
}
