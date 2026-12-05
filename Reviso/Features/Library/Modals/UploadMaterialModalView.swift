import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct UploadMaterialModalView: View {
    @Environment(AppStore.self) private var store
    let chapter: ChapterItem
    let subjectName: String
    @Binding var isPresented: Bool

    @State private var selectedSource: MaterialImportSource = .pdf
    @State private var importedPayload: ImportedMaterialPayload?
    @State private var availableTopics: [String] = []
    @State private var selectedTopics: Set<String> = []
    @State private var customTopicText: String = ""

    @State private var showFileImporter = false
    @State private var showDocumentScanner = false
    @State private var showPhotosPicker = false
    @State private var showPasteNotes = false
    @State private var pastedTitle: String = ""
    @State private var pastedText: String = ""
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    @State private var isExtracting = false
    @State private var isGenerating = false
    @State private var showTextPreview = false
    @State private var errorMessage: String?

    private var allowedImportTypes: [UTType] {
        var types: [UTType] = [.pdf, .image, .plainText, .rtf, .utf8PlainText]
        for ext in ["md", "docx"] {
            if let type = UTType(filenameExtension: ext) { types.append(type) }
        }
        return types
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        if !isGenerating {
                            isPresented = false
                        }
                    }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 10) {
                                    Text("Upload material")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundStyle(Color.appHeading)

                                    Label(AppleIntelligenceService.engineBadgeTitle, systemImage: "apple.intelligence")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color.appPrimaryDeep)
                                        .padding(.horizontal, 10)
                                        .frame(height: 24)
                                        .background(Capsule().fill(Color.appPrimaryTint))
                                }
                                Text("\(chapter.title) · \(subjectName)")
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Color.appSecondaryText)
                            }
                            Spacer()
                            Button {
                                isPresented = false
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.appLabel(.semibold))
                                    .foregroundStyle(Color.appSecondaryText)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(Color.appBackground))
                            }
                            .buttonStyle(.plain)
                            .disabled(isGenerating)
                        }

                        // Source tabs (PDF / Camera / Photos)
                        HStack(spacing: 12) {
                            ForEach(MaterialImportSource.allCases) { source in
                                let isChosen = !showPasteNotes && selectedSource == source
                                Button {
                                    showPasteNotes = false
                                    selectedSource = source
                                    errorMessage = nil
                                    triggerPicker(for: source)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: source.iconName)
                                            .font(.system(size: 16))
                                            .foregroundStyle(isChosen ? Color.appPrimaryDeep : Color.appSecondaryText)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(source.rawValue)
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(isChosen ? Color.appPrimaryDeep : Color.appHeading)
                                            Text(source.subtitle)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(Color.appSecondaryText)
                                        }
                                        Spacer()
                                        if isChosen {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 16))
                                                .foregroundStyle(Color.appPrimaryDeep)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 60)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(isChosen ? Color.appPrimaryTint : Color.appSurface)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14)
                                            .stroke(isChosen ? Color.appPrimary : Color.appBorder, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Secondary Paste / Simulator Scan Action Row
                        HStack(spacing: 10) {
                            if selectedSource == .camera && !DocumentScannerView.isSupported {
                                Text("Camera unavailable on Simulator:")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.appSecondaryText)

                                Button("Pick Scan File") {
                                    showFileImporter = true
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.appPrimaryDeep)

                                Button("Pick Scan Photos") {
                                    showPhotosPicker = true
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.appPrimaryDeep)
                            }

                            Spacer()

                            Button {
                                showPasteNotes.toggle()
                                errorMessage = nil
                            } label: {
                                Label(showPasteNotes ? "Hide Note Editor" : "Paste / Type Notes", systemImage: "square.and.pencil")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(Color.appPrimaryDeep)
                            }
                            .buttonStyle(.plain)
                        }

                        if let errorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Color.appDestructive)
                                Text(errorMessage)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.appDestructive)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appDestructive.opacity(0.08)))
                        }

                        if showPasteNotes {
                            VStack(alignment: .leading, spacing: 10) {
                                TextField("Note title (e.g., \(chapter.title) Summary)", text: $pastedTitle)
                                    .textFieldStyle(.plain)
                                    .font(.appBody(.semibold))
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.appBackground))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.appBorder, lineWidth: 1))

                                ZStack(alignment: .topLeading) {
                                    if pastedText.isEmpty {
                                        Text("Paste textbook paragraphs, bullet points, or class notes here…")
                                            .font(.system(size: 13.5))
                                            .foregroundStyle(Color.appSecondaryText)
                                            .padding(14)
                                    }
                                    TextEditor(text: $pastedText)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Color.appHeading)
                                        .scrollContentBackground(.hidden)
                                        .frame(height: 118)
                                        .padding(6)
                                }
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.appBackground))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.appBorder, lineWidth: 1))

                                HStack {
                                    Spacer()
                                    Button("Analyze Notes") {
                                        analyzePastedText()
                                    }
                                    .font(.appLabel(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .frame(height: 36)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.appPrimaryDeep))
                                    .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).count < 15)
                                }
                            }
                        }

                        if isExtracting {
                            HStack(spacing: 12) {
                                ProgressView()
                                    .tint(Color.appPrimaryDeep)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Reading document & running Vision OCR…")
                                        .font(.appBody(.semibold))
                                        .foregroundStyle(Color.appHeading)
                                    Text("Extracting key concepts with \(AppleIntelligenceService.engineBadgeTitle)")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                                Spacer()
                            }
                            .padding(16)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.appBackground))
                        } else if let payload = importedPayload {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 14) {
                                    if let imgData = payload.previewImageData, let thumb = UIImage(data: imgData) {
                                        Image(uiImage: thumb)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 44, height: 52)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    } else {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10)
                                                .fill(Color.appPrimaryTint)
                                                .frame(width: 44, height: 44)
                                            Image(systemName: "doc.text.fill")
                                                .foregroundStyle(Color.appPrimaryDeep)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(payload.title)
                                            .font(.system(size: 14.5, weight: .semibold))
                                            .foregroundStyle(Color.appHeading)
                                            .lineLimit(1)
                                        Text("\(payload.pageSummary) · \(payload.wordCount) words extracted")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Color.appSecondaryText)
                                    }
                                    Spacer()
                                    Button {
                                        importedPayload = nil
                                        showTextPreview = false
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.appCaption(.semibold))
                                            .foregroundStyle(Color.appSecondaryText)
                                            .frame(width: 28, height: 28)
                                    }
                                    .buttonStyle(.plain)
                                }

                                DisclosureGroup("Extracted text preview", isExpanded: $showTextPreview) {
                                    ScrollView {
                                        Text(payload.extractedText)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(Color.appBody)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .frame(maxHeight: 110)
                                    .padding(.top, 4)
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.appPrimaryDeep)
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.appBackground))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.appBorder, lineWidth: 1))
                        } else if !showPasteNotes {
                            // Empty Pick Zone
                            Button {
                                triggerPicker(for: selectedSource)
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: selectedSource == .photos ? "photo.on.rectangle.angled" : (selectedSource == .camera ? "doc.viewfinder" : "arrow.up.doc"))
                                        .font(.system(size: 24, weight: .medium))
                                        .foregroundStyle(Color.appPrimaryDeep)
                                    Text(selectedSource == .photos
                                         ? "Select one or multiple Photos for \(chapter.title)"
                                         : "Select a \(selectedSource.rawValue) to import into \(chapter.title)")
                                        .font(.appBody(.bold))
                                        .foregroundStyle(Color.appHeading)
                                    Text(selectedSource == .photos
                                         ? "Select up to 20 photos at once (PNG/JPG/HEIC) with multi-page Vision OCR"
                                         : "Supports PDF, Word (.docx), PNG/JPG/HEIC images (with OCR), TXT, Markdown, and RTF")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                                        .foregroundStyle(Color.appPrimary.opacity(0.45))
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if importedPayload != nil {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Topics detected in this material")
                                            .font(.system(size: 14.5, weight: .bold))
                                            .foregroundStyle(Color.appHeading)
                                        Text("\(selectedTopics.count) topic\(selectedTopics.count == 1 ? "" : "s") selected · Extracted strictly from your uploaded content")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Color.appSecondaryText)
                                    }
                                    Spacer()
                                }

                                LazyVGrid(
                                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                    spacing: 10
                                ) {
                                    ForEach(availableTopics, id: \.self) { topicTitle in
                                        let isSelected = selectedTopics.contains(topicTitle)
                                        Button {
                                            if isSelected {
                                                selectedTopics.remove(topicTitle)
                                            } else {
                                                selectedTopics.insert(topicTitle)
                                            }
                                        } label: {
                                            HStack {
                                                Text(topicTitle)
                                                    .font(.system(size: 12.5, weight: .medium))
                                                    .foregroundStyle(Color.appHeading)
                                                    .lineLimit(1)
                                                Spacer()
                                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 16))
                                                    .foregroundStyle(Color.appPrimaryDeep)
                                            }
                                            .padding(.horizontal, 14)
                                            .frame(height: 38)
                                            .background(Capsule().fill(Color.appSurface))
                                            .overlay(Capsule().stroke(Color.appPrimary.opacity(isSelected ? 0.6 : 0.25), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                HStack(spacing: 8) {
                                    TextField("Add custom topic tag…", text: $customTopicText)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12.5))
                                        .padding(.horizontal, 12)
                                        .frame(height: 34)
                                        .background(Capsule().fill(Color.appBackground))
                                        .overlay(Capsule().stroke(Color.appBorder, lineWidth: 1))

                                    Button("Add") {
                                        let clean = customTopicText.trimmingCharacters(in: .whitespacesAndNewlines)
                                        guard !clean.isEmpty else { return }
                                        if !availableTopics.contains(clean) {
                                            availableTopics.append(clean)
                                        }
                                        selectedTopics.insert(clean)
                                        customTopicText = ""
                                    }
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(Color.appPrimaryDeep)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(Capsule().fill(Color.appPrimaryTint))
                                }
                            }
                        }

                        HStack(spacing: 12) {
                            Spacer()
                            Button {
                                isPresented = false
                            } label: {
                                Text("Cancel")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.appHeading)
                                    .padding(.horizontal, 22)
                                    .frame(height: 44)
                                    .surfaceCard(12)
                            }
                            .buttonStyle(.plain)
                            .disabled(isGenerating)

                            Button {
                                importAndGenerateStudyPack()
                            } label: {
                                HStack(spacing: 8) {
                                    if isGenerating {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                            .tint(.white)
                                    } else {
                                        Image(systemName: "apple.intelligence")
                                    }
                                    Text(isGenerating ? "Generating with AI…" : "Import & Generate Content")
                                }
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(importedPayload == nil ? Color.appPrimaryDeep.opacity(0.4) : Color.appPrimaryDeep)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(importedPayload == nil || isGenerating || isExtracting)
                        }
                        .padding(.top, 6)
                    }
                    .padding(28)
                    .frame(width: min(640, max(320, proxy.size.width - 40)))
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.appSurface)
                            .shadow(color: .black.opacity(0.18), radius: 28, x: 0, y: 16)
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                }
            }
        }
        .onAppear {
            availableTopics = chapter.topics.map(\.title)
            selectedTopics = Set(availableTopics)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: allowedImportTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                handlePickedFileURL(url)
            case .failure(let error):
                errorMessage = "Could not open file picker: \(error.localizedDescription)"
            }
        }
        .photosPicker(
            isPresented: $showPhotosPicker,
            selection: $selectedPhotoItems,
            maxSelectionCount: 20,
            matching: .images
        )
        .onChange(of: selectedPhotoItems) { _, items in
            guard !items.isEmpty else { return }
            let batch = items
            selectedPhotoItems = []
            handlePickedPhotos(batch)
        }
        .fullScreenCover(isPresented: $showDocumentScanner) {
            DocumentScannerView(
                onScanComplete: { images in
                    showDocumentScanner = false
                    handleScannedImages(images)
                },
                onCancel: {
                    showDocumentScanner = false
                },
                onFailure: { error in
                    showDocumentScanner = false
                    errorMessage = "Camera scanner error: \(error.localizedDescription)"
                }
            )
            .ignoresSafeArea()
        }
    }

    private func triggerPicker(for source: MaterialImportSource) {
        switch source {
        case .pdf:
            showFileImporter = true
        case .photos:
            showPhotosPicker = true
        case .camera:
            if DocumentScannerView.isSupported {
                showDocumentScanner = true
            }
        }
    }

    private func handlePickedFileURL(_ url: URL) {
        isExtracting = true
        errorMessage = nil
        Task {
            do {
                let payload = try await MaterialImportService.importFile(from: url)
                let detected = await AppleIntelligenceService.detectTopics(from: payload.extractedText, chapter: chapter)
                await MainActor.run {
                    applyExtractedPayload(payload, detectedTopics: detected)
                }
            } catch {
                await MainActor.run {
                    isExtracting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func handlePickedPhotos(_ items: [PhotosPickerItem]) {
        isExtracting = true
        errorMessage = nil
        Task {
            do {
                var imageDataList: [Data] = []
                for item in items {
                    if let data = try await item.loadTransferable(type: Data.self) {
                        imageDataList.append(data)
                    }
                }
                guard !imageDataList.isEmpty else {
                    throw MaterialImportError.unreadableContent
                }
                let payload = try await MaterialImportService.importMultiplePhotos(
                    imageDataList,
                    chapterTitle: chapter.title
                )
                let detected = await AppleIntelligenceService.detectTopics(from: payload.extractedText, chapter: chapter)
                await MainActor.run {
                    applyExtractedPayload(payload, detectedTopics: detected)
                }
            } catch {
                await MainActor.run {
                    isExtracting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func handleScannedImages(_ images: [UIImage]) {
        isExtracting = true
        errorMessage = nil
        Task {
            do {
                let payload = try await MaterialImportService.importScannedImages(images, chapterTitle: chapter.title)
                let detected = await AppleIntelligenceService.detectTopics(from: payload.extractedText, chapter: chapter)
                await MainActor.run {
                    applyExtractedPayload(payload, detectedTopics: detected)
                }
            } catch {
                await MainActor.run {
                    isExtracting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func analyzePastedText() {
        isExtracting = true
        errorMessage = nil
        let rawTitle = pastedTitle.isEmpty ? "\(chapter.title) — Notes" : pastedTitle
        Task {
            do {
                let payload = try MaterialImportService.importPastedText(pastedText, title: rawTitle)
                let detected = await AppleIntelligenceService.detectTopics(from: payload.extractedText, chapter: chapter)
                await MainActor.run {
                    showPasteNotes = false
                    applyExtractedPayload(payload, detectedTopics: detected)
                }
            } catch {
                await MainActor.run {
                    isExtracting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func applyExtractedPayload(_ payload: ImportedMaterialPayload, detectedTopics: [String]) {
        importedPayload = payload
        // Strictly keep ONLY topics extracted from the user's provided material (never merge unrelated chapter syllabus topics)
        var strictTopics: [String] = []
        for topic in detectedTopics {
            let clean = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && !strictTopics.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                strictTopics.append(clean)
            }
        }
        availableTopics = strictTopics
        selectedTopics = Set(strictTopics)
        isExtracting = false
    }

    private func importAndGenerateStudyPack() {
        guard let payload = importedPayload else { return }
        isGenerating = true
        errorMessage = nil
        let chosenTopics = availableTopics.filter { selectedTopics.contains($0) }

        Task {
            do {
                let pack = try await Task.detached(priority: .userInitiated) {
                    try await AppleIntelligenceService.generateStudyPack(
                        for: chapter,
                        subjectName: subjectName,
                        sourceTitle: payload.title,
                        extractedText: payload.extractedText,
                        selectedTopics: chosenTopics
                    )
                }.value
                await MainActor.run {
                    store.applyImportedStudyPack(
                        for: chapter,
                        title: payload.title,
                        sourceType: payload.sourceType,
                        pageSummary: payload.pageSummary,
                        extractedText: payload.extractedText,
                        localFileName: payload.localFileName,
                        wordCount: payload.wordCount,
                        pack: pack
                    )
                    isGenerating = false
                    isPresented = false
                }
            } catch {
                isGenerating = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
