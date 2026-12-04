import SwiftUI

struct LibraryView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List(store.subjects) { subject in
            Text(subject.title)
        }
        .overlay {
            if store.subjects.isEmpty {
                FeaturePlaceholderView(
                    title: "No Subjects",
                    systemImage: "books.vertical",
                    description: "Your subjects will appear here."
                )
            }
        }
        .navigationTitle("Library")
    }
}
