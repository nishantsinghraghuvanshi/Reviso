import SwiftUI

/// One flashcard in a deck: a tinted tile with the card number, question, topic and review schedule.
/// Shared by the chapter workspace and the subject-level flashcards screen so both read as the same deck.
struct FlashcardTileView: View {
    let card: FlashcardItem
    let number: Int
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private var palette: (bg: Color, border: Color) {
        switch card.tintIndex % 4 {
        case 0: return (Color(red: 0.914, green: 0.961, blue: 0.925), Color(red: 0.78, green: 0.89, blue: 0.81))
        case 1: return (Color(red: 0.996, green: 0.965, blue: 0.847), Color(red: 0.95, green: 0.88, blue: 0.65))
        case 2: return (Color(red: 0.902, green: 0.945, blue: 0.996), Color(red: 0.76, green: 0.86, blue: 0.98))
        default: return (Color(red: 0.992, green: 0.933, blue: 0.890), Color(red: 0.94, green: 0.82, blue: 0.74))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(String(format: "CARD %02d", number))
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.appPrimaryDeep)

                Spacer()

                if let onEdit {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.appCaption(.semibold))
                            .foregroundStyle(Color.appPrimaryDeep)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.appSurface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit card")
                }

                if let onDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.appCaption(.semibold))
                            .foregroundStyle(Color.appDestructive)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.appSurface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete card")
                }
            }

            Text(card.question)
                .font(.appBodyLarge(.bold))
                .foregroundStyle(Color(red: 0.094, green: 0.082, blue: 0.157))
                .multilineTextAlignment(.leading)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text("Topic: \(card.topicTitle)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(red: 0.29, green: 0.27, blue: 0.37))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(scheduleLabel)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color.appPrimaryDeep)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(Color.white.opacity(0.75)))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.bg))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private var scheduleLabel: String {
        guard let next = card.nextReviewAt else { return "Due today" }
        let cal = Calendar.current
        if cal.isDateInToday(next) || next < cal.startOfDay(for: Date()) { return "Due today" }
        if cal.isDateInTomorrow(next) { return "Tomorrow" }
        let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: next)).day ?? 1)
        return "In \(days)d"
    }
}
