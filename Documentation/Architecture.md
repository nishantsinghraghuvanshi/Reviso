# Architecture

The repository keeps app sources and assets under `Reviso/`. Xcode synchronizes that folder with the **Reviso** app target and synchronizes `Tests/` with **RevisoTests**. Documentation and GitHub files live at the repository root.

| Folder | Responsibility |
| --- | --- |
| `App/` | App entry point, composition, and top-level navigation |
| `Core/Models/` | Shared data models |
| `Core/Store/` | Observable app state and feature-specific store operations |
| `Core/Services/` | Persistence, document reading, and service interfaces |
| `Core/Mocks/` | Sample data and test doubles |
| `Core/Utilities/` | Shared logic without SwiftUI dependencies |
| `Shared/` | Reusable SwiftUI components, modals, theme values, and extensions |
| `Features/` | Screens and logic for each feature |
| `Resources/` | App assets |

`RevisoApp` injects one `AppStore` through the SwiftUI environment. Views read observable state and use store methods to make changes. The store saves edits through `PersistenceService` before publishing the new state.

See [Navigation](Navigation.md) for the app shell and [Team responsibilities](TeamResponsibilities.md) for feature ownership.
