import Observation

@MainActor
@Observable
final class AppRouter {
    enum Tab: Hashable {
        case dashboard
        case library
        case practice
        case buddy
    }

    var selectedTab: Tab = .dashboard
}
