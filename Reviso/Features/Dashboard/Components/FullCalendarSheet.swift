import SwiftUI

struct ScheduledReviewSession: Identifiable, Hashable {
    enum Mode: Hashable {
        case flashcards([FlashcardItem])
        case quiz([QuizQuestionItem])
    }

    let id = UUID()
    let subjectName: String
    let subjectID: String
    let chapter: ChapterItem
    let mode: Mode
    var narrative: Bool = false
}

struct FullCalendarSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Binding var selectedDate: Date

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker(
                    "Revision Schedule",
                    selection: $selectedDate,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .tint(Color.appPrimaryDeep)
                .padding()

                let scheduled = store.scheduledTopics(on: selectedDate)
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(Color.appPrimaryDeep)
                    Text(scheduled.isEmpty
                         ? "No topics scheduled on this date"
                         : "\(scheduled.count) \(scheduled.count == 1 ? "topic" : "topics") scheduled on this date")
                        .font(.appBody(.semibold))
                        .foregroundStyle(Color.appHeading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.appPrimaryTint))

                if !scheduled.isEmpty {
                    List(scheduled) { topic in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(topic.topicTitle)
                                .font(.appBody(.bold))
                            Text("\(topic.chapterTitle) · \(topic.subjectName)")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.appSecondaryText)
                        }
                    }
                    .listStyle(.plain)
                } else {
                    Spacer()
                }
            }
            .navigationTitle("Revision Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
