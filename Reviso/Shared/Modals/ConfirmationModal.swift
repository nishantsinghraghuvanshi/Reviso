import SwiftUI

struct ConfirmationModal: ViewModifier {
    let title: LocalizedStringKey
    let confirmTitle: LocalizedStringKey
    var confirmRole: ButtonRole?
    @Binding var isPresented: Bool
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(title, isPresented: $isPresented, titleVisibility: .visible) {
            Button(confirmTitle, role: confirmRole, action: onConfirm)
            Button("Cancel", role: .cancel) {}
        }
    }
}
