import SwiftUI

struct DashboardView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            LabeledContent("Subjects", value: store.subjects.count.formatted())
        }
        .navigationTitle("Dashboard")
    }
}
