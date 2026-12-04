# Reviso

Open `Reviso.xcodeproj` in Xcode 26 or later and run the **Reviso** target on an iPhone or iPad simulator. The app targets iOS 18 and later. On-device generation uses Apple's Foundation Models framework on iOS 26 or later when the model is available.

## Project structure

```text
Reviso/
├── App/                        # Person 1 · app entry point, coordinator, tab shell
│   ├── RevisoApp.swift
│   ├── RootCoordinatorView.swift
│   └── MainShellView.swift
├── Core/
│   ├── Models/                 # Subjects, books, chapters, flashcards
│   ├── Store/                  # Observable AppStore and local persistence
│   └── Services/               # AppleIntelligenceService
├── Shared/
│   ├── Components/
│   └── Theme/
├── Features/
│   ├── Dashboard/              # Person 1
│   ├── Authentication/         # Person 1
│   ├── Profile/                # Person 1
│   ├── Library/                # Person 2
│   │   ├── Browsing/
│   │   ├── ChapterWorkspace/
│   │   └── NoteReader/
│   ├── Practice/               # Person 3
│   │   ├── Flashcards/
│   │   ├── Quiz/
│   │   ├── ExplainItBack/
│   │   └── MindMaps/
│   └── Buddy/                  # Person 4 · voice manager, commands, Siri
└── Resources/
    └── Assets.xcassets/
```

Xcode automatically includes Swift files and assets added under `Reviso/` in the app target. Empty feature folders are tracked with `.gitkeep` files.
