# Navigation

`RevisoApp` presents `RootCoordinatorView`, which owns an `AppRouter` and passes it to `MainShellView`. The shell binds its tab selection to `AppRouter.selectedTab` and gives each tab its own `NavigationStack`.

| Tab | Entry view |
| --- | --- |
| Dashboard | `Features/Dashboard/Views/DashboardView.swift` |
| Library | `Features/Library/Browsing/LibraryView.swift` |
| Practice | `Features/Practice/PracticeView.swift` |
| Buddy | `Features/Buddy/Views/BuddyView.swift` |

Chapter workspace screens can use `ChapterWorkspaceTab` for their local selection. Authentication and Profile have their own feature folders for their eventual entry points.
