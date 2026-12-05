import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct EditFlashcardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let card: FlashcardItem
    let onSave: (FlashcardItem) -> Void

    @State private var question: String = ""
    @State private var answer: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    TextEditor(text: $question)
                        .frame(minHeight: 80)
                }
                Section("Answer") {
                    TextEditor(text: $answer)
                        .frame(minHeight: 110)
                }
            }
            .navigationTitle("Edit Flashcard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var copy = card
                        copy.question = question
                        copy.answer = answer
                        onSave(copy)
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            question = card.question
            answer = card.answer
        }
    }
}
