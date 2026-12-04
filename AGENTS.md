# Reviso

- Open `Reviso.xcodeproj` with Xcode 26 or later. The app targets iOS 18 and later and uses Swift 6.
- Keep app code and assets under `Reviso/`. Place tests under `Tests/` in the matching area. Xcode synchronizes both folders with their targets.
- Put feature code in its corresponding `Features/` folder. Put reusable SwiftUI views in `Shared/` and shared models, service boundaries, and persistence in `Core/`.
- Add store operations to the matching `AppStore` extension. Preserve compatibility with existing stored library data when changing models or persistence.
- Run tests through the shared **Reviso** scheme. See [Team responsibilities](Documentation/TeamResponsibilities.md) for ownership.
