# Shared state and theme values

| Value | How to use it |
| --- | --- |
| `AppStore.subjects` | Read the library from the store injected with `@Environment(AppStore.self)`. Use the library, notes, and practice store methods for edits. |
| `AppStore.user` | Read the optional local profile. Use `updateProfile` or `clearProfile` to change it. |
| `AppRouter.selectedTab` | Read or change the active tab through the router owned by the root coordinator. |
| `AppColors.accent` | Use the system accent color for shared controls. |
| `AppTypography.title` and `body` | Use Dynamic Type text styles in shared views. |
| `AppSpacing.small`, `medium`, and `large` | Use shared spacing values of 8, 16, and 24 points. |

Keep transient screen state in its view or view model. Put state in the app store when it belongs to the app or is shared across features.
