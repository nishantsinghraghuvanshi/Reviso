import SwiftUI

struct GlassCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(AppSpacing.medium)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppSpacing.medium))
    }
}
