import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct GenerateFlashcardsModalView: View {
    @Environment(AppStore.self) private var store
    let chapter: ChapterItem
    let subjectName: String
    let studentClass: StudentClass
    let savedNotesCount: Int
    @Binding var isPresented: Bool

    @State private var cardCount: Int = 20
    @State private var focus: FlashcardFocus = .balanced
    @State private var isGenerating = false
    @State private var generationMessage: String?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        if !isGenerating { isPresented = false }
                    }

                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        HStack(spacing: 10) {
                            Text("Generate flashcards")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color.appHeading)
                            Label(AppleIntelligenceService.engineBadgeTitle, systemImage: "apple.intelligence")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.appPrimaryDeep)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(Capsule().fill(Color.appPrimaryTint))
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
                        .disabled(isGenerating || !store.hasImportedMaterial(forChapter: chapter.id))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(subjectName.uppercased()) · \(studentClass.fullLabel.uppercased())")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.appPrimaryDeep)
                        Text(chapter.title)
                            .font(.system(size: 16.5, weight: .bold))
                            .foregroundStyle(Color.appHeading)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.appPrimaryTint))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Number of cards")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Color.appHeading)

                        HStack(spacing: 4) {
                            ForEach([10, 20, 30], id: \.self) { count in
                                let isSelected = cardCount == count
                                Button {
                                    cardCount = count
                                } label: {
                                    Text("\(count)")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(isSelected ? .white : Color.appHeading)
                                        .frame(width: 72, height: 34)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? Color.appPrimaryDeep : Color.clear))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryTint))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Focus")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Color.appHeading)

                        HStack(spacing: 10) {
                            ForEach(FlashcardFocus.allCases) { item in
                                let isSelected = focus == item
                                Button {
                                    focus = item
                                } label: {
                                    Text(item.rawValue)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(isSelected ? .white : Color.appHeading)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(isSelected ? Color.appPrimaryDeep : Color.appSurface))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? Color.appPrimaryDeep : Color.appBorder, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Generate from")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Color.appHeading)

                        Text(store.hasImportedMaterial(forChapter: chapter.id)
                             ? "Uploaded material · \(savedNotesCount) documents"
                             : UploadedStudyContent.importMessage)
                            .font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                        if let generationMessage { Text(generationMessage).font(.system(size: 13)) }

                    }

                    HStack(spacing: 12) {
                        Spacer()
                        Button {
                            isPresented = false
                        } label: {
                            Text("Cancel")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.appHeading)
                                .padding(.horizontal, 20)
                                .frame(height: 42)
                                .surfaceCard(12)
                        }
                        .buttonStyle(.plain)
                        .disabled(isGenerating || !store.hasImportedMaterial(forChapter: chapter.id))

                        Button {
                            runFlashcardGeneration()
                        } label: {
                            HStack(spacing: 8) {
                                if isGenerating {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .tint(.white)
                                } else {
                                    Image(systemName: "apple.intelligence")
                                }
                                Text(isGenerating ? "Generating…" : "Generate \(cardCount) flashcards")
                            }
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .frame(height: 42)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimaryDeep))
                        }
                        .buttonStyle(.plain)
                        .disabled(isGenerating || !store.hasImportedMaterial(forChapter: chapter.id))
                    }
                    .padding(.top, 4)
                }
                .padding(28)
                .frame(width: min(560, max(320, proxy.size.width - 40)))
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.appSurface)
                        .shadow(color: .black.opacity(0.18), radius: 28, x: 0, y: 16)
                )
            }
        }
    }

    private func sourceChip(label: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isOn.wrappedValue ? "checkmark" : "plus")
                    .font(.system(size: 11, weight: .bold))
                Text(label)
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(isOn.wrappedValue ? Color.appPrimaryDeep : Color.appSecondaryText)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(isOn.wrappedValue ? Color.appPrimaryTint : Color.appBackground))
        }
        .buttonStyle(.plain)
    }

    private func runFlashcardGeneration() {
        isGenerating = true
        generationMessage = nil
        let notesText = store.combinedNotesText(forChapter: chapter.id)
        guard UploadedStudyContent.isReadable(notesText) else {
            isGenerating = false; generationMessage = UploadedStudyContent.importMessage; return
        }
        let targetChapter = chapter
        let targetSubject = subjectName
        let requestedCount = cardCount
        let selectedFocus = focus

        Task {
            let result = await Task.detached(priority: .userInitiated) {
                await AppleIntelligenceService.generateFlashcards(
                    for: targetChapter,
                    subjectName: targetSubject,
                    count: requestedCount,
                    focus: selectedFocus,
                    notesText: notesText,
                    preferredTopics: []
                )
            }.value
            await MainActor.run {
                let beforeCount = store.flashcards(forChapter: chapter.id).count
                store.appendGeneratedFlashcards(result.cards)
                let addedCount = store.flashcards(forChapter: chapter.id).count - beforeCount
                isGenerating = false
                if result.cards.isEmpty {
                    generationMessage = UploadedStudyError.insufficientContent.localizedDescription
                } else if addedCount == 0 && beforeCount > 0 {
                    generationMessage = "All \(beforeCount) flashcards from your uploaded notes are already in this deck."
                } else {
                    isPresented = false
                }
            }
        }
    }
}
