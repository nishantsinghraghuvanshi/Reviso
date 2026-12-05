import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct NoteDocumentReaderSheet: View {
    @Environment(\.dismiss) private var dismiss
    let document: StudyNoteDocument
    let onDelete: () -> Void

    private enum ReaderTab: String, CaseIterable, Identifiable {
        case summary = "AI Summary"
        case rawText = "Extracted Text"
        case pdf = "Original PDF"

        var id: String { rawValue }
    }

    @State private var selectedTab: ReaderTab = .summary
    @State private var questionText: String = ""
    @State private var aiAnswer: String = ""
    @State private var isAsking = false

    private var pdfURL: URL? {
        guard let url = MaterialImportService.localFileURL(for: document.localFileName),
              url.pathExtension.lowercased() == "pdf" else {
            return nil
        }
        return url
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View Mode", selection: $selectedTab) {
                    ForEach(ReaderTab.allCases) { tab in
                        if tab == .pdf && pdfURL == nil {
                            EmptyView()
                        } else {
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
                .padding(.top, 12)

                switch selectedTab {
                case .summary:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack {
                                Text("\(document.sourceType) · \(document.pageSummary)")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.appSecondaryText)
                                Spacer()
                                Label(document.generatedBy, systemImage: "apple.intelligence")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.appPrimaryDeep)
                            }

                            // Ask Reviso AI inline bar
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Ask \(AppleIntelligenceService.engineBadgeTitle) about this note")
                                    .font(.appLabel(.bold))
                                    .foregroundStyle(Color.appHeading)

                                HStack(spacing: 10) {
                                    TextField("Ask a question or ask for a quick exam summary…", text: $questionText)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13.5))
                                        .padding(.horizontal, 12)
                                        .frame(height: 38)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.appSurface))

                                    Button {
                                        askAI()
                                    } label: {
                                        if isAsking {
                                            ProgressView().tint(.white)
                                        } else {
                                            Text("Ask AI")
                                                .font(.appLabel(.bold))
                                        }
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                    .frame(height: 38)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.appPrimaryDeep))
                                    .disabled(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAsking)
                                }

                                if !aiAnswer.isEmpty {
                                    Text(aiAnswer)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Color.appHeading)
                                        .padding(12)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.appSurface))
                                }
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.appPrimaryTint))

                            ForEach(document.sections) { section in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(section.heading)
                                        .font(.headline)
                                        .foregroundStyle(Color.appHeading)
                                    Text(section.body)
                                        .font(.body)
                                        .foregroundStyle(Color.appBody)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.appBackground))
                            }
                        }
                        .padding(24)
                    }

                case .rawText:
                    ScrollView {
                        Text(document.extractedText.isEmpty ? "No plain text stored." : document.extractedText)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.appBody)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24)
                            .textSelection(.enabled)
                    }

                case .pdf:
                    if let url = pdfURL {
                        DocumentPDFPreviewView(url: url)
                            .padding(.top, 12)
                    }
                }
            }
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Color.appDestructive)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func askAI() {
        let query = questionText
        isAsking = true
        Task {
            let context = document.extractedText.isEmpty
                ? document.sections.map { "\($0.heading): \($0.body)" }.joined(separator: "\n")
                : document.extractedText
            let result = await AppleIntelligenceService.answerStudyQuestion(
                question: query,
                chapterTitle: document.title,
                notesContext: context
            )
            await MainActor.run {
                aiAnswer = result.answer
                isAsking = false
            }
        }
    }
}
