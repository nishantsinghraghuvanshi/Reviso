# Reviso

Open `Reviso.xcodeproj` in Xcode 26 or later and run the **Reviso** target on an iPhone or iPad simulator. The app targets iOS 18 and later. On-device generation uses Apple's Foundation Models framework on iOS 26 or later when the model is available.

Select an iOS simulator and use **Product → Test** in Xcode to run the **RevisoTests** target through the shared **Reviso** scheme.

## Project structure

```text
.
├── Reviso/
│   ├── App/             # Entry point, coordinator, shell, and router
│   ├── Core/            # Models, store, services, protocols, mocks, and utilities
│   ├── Shared/          # Components, modals, theme, and extensions
│   ├── Features/        # Dashboard, Authentication, Profile, Library, Practice, and Buddy
│   └── Resources/
│       └── Assets.xcassets/
├── Tests/               # Core, Library, Practice, and Buddy
├── Documentation/
├── .github/
├── Reviso.xcodeproj
└── AGENTS.md
```

Xcode automatically includes sources and assets under `Reviso/` in the app target and sources under `Tests/` in the test target. Empty folders are tracked with `.gitkeep` files.

See the [architecture](Documentation/Architecture.md) and [team responsibilities](Documentation/TeamResponsibilities.md) for more detail.
