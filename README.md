# Reviso — Study From Your Material

Reviso is an iPad study app with a Library, flashcards, quizzes, Explain It Back, concept maps, and spoken or typed navigation.

## Source-only study

Import a PDF, Word `.docx`, image, camera scan, text file, Markdown, RTF, or pasted notes into a chapter. Reviso reads the full document, uses OCR on scanned PDF pages, and keeps source headings and page references when available.

Every study activity uses that imported text. The app does not supply textbook facts, built-in sample questions, or general-knowledge answers. With no readable material in a chapter, generation stays unavailable and the app prompts the student to import material. Questions that the upload cannot answer receive a missing-information message. A small source can produce fewer cards or questions than requested; the app does not invent material to fill a count.

Saved activities link to their original upload. Removing that upload makes those activities unavailable. Older cards or quizzes without a source link can be regenerated from saved imported notes.

Library opens with all selected subjects. Choose a subject, then a book, then a chapter.

## Mind maps

Maps select up to five major concepts, up to three important child concepts per node, and at most 24 visible concepts overall. Smaller sources use fewer branches. Relationships follow the source hierarchy or explicit relationships in its text. Supporting explanations, formulas, examples, and omitted topics remain in the node details and source notes.

Explore starts with the major concepts. Tap to expand branches; pinch or use the controls to zoom and pan. Full map preview shows the selected hierarchy together. Both views share a layout that measures labels and reserves separate space for each subtree.

## Run

Open `Reviso.xcodeproj` in Xcode 26.2 or later and select an iPad Simulator or physical iPad. The app targets iPadOS 18 and later. Grant camera, microphone, and speech permissions when using those features.

```bash
xcodebuild -project Reviso.xcodeproj -scheme Reviso -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

## Voice and typed commands

After importing material, commands such as “Open my Science Library”, “Make flashcards for this chapter”, “Quiz me on [an uploaded topic]”, “Explain this topic”, “Summarize my notes”, and “Show a mind map” use the chapter's uploaded text. Follow-up questions, extra quiz questions, and short revision plans use the same source requirement.

## Verification

With an iPad Simulator booted:

```bash
python3 Tests/run-import-regressions.py
```

The import suite generates its own fixtures and checks all study modes with and without material, source quotations and provenance, deleted uploads, 50-topic extraction, Word text and tables, a 40-page hybrid PDF, compact map hierarchy, unsupported-content removal, and layout spacing. Verify rendering and interaction by updating the existing Reviso app; do not create or install additional preview or test apps.

The runner accepts a Simulator device UDID as its first argument. No third-party test dependencies are required.

## Storage and import limits

Profiles, imported text, study activities, and revision history are stored locally using UserDefaults and `Documents/ImportedMaterials/`. OCR quality depends on the scan. Older `.doc` files should be saved as `.docx` or PDF before importing. On Simulator, typed commands provide an alternative when microphone recognition is unavailable.
