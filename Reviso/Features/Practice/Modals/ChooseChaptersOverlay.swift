import SwiftUI

struct ChooseChaptersOverlay: View {
    let subjectName: String
    let studentClass: StudentClass
    let books: [BookItem]
    @Binding var selection: Set<String>
    let onApply: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.32).ignoresSafeArea().onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Choose chapters")
                            .font(.appHeading(.bold))
                            .foregroundStyle(Color.appHeading)
                        Text("Select one or more chapters.")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.appSecondaryText)
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.appLabel(.semibold))
                            .foregroundStyle(Color.appSecondaryText)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    Text(books.map(\.disciplineTitle).joined(separator: " & "))
                        .font(.appCaption(.semibold))
                        .foregroundStyle(Color.appPrimary)
                    Spacer()
                    Text("Multi-select enabled")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.appSecondaryText)
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 10) {
                        ForEach(books) { book in
                            ForEach(book.chapters) { chapter in
                                let isChecked = selection.contains(chapter.id)
                                Button {
                                    if isChecked {
                                        selection.remove(chapter.id)
                                    } else {
                                        selection.insert(chapter.id)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 18))
                                            .foregroundStyle(Color.appPrimary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(chapter.title)
                                                .font(.appLabel(.semibold))
                                                .foregroundStyle(Color.appHeading)
                                                .lineLimit(1)
                                            Text("\(book.disciplineTitle) · \(studentClass.fullLabel)")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color.appSecondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(Color.appSecondaryText)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 54)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(isChecked ? Color.appPrimaryTint : Color.appSurface))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.appBorder, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(maxHeight: 330)

                Divider().overlay(Color.appBorder)

                HStack {
                    Button {
                        selection.removeAll()
                    } label: {
                        Text("Clear all")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.appBody)
                            .frame(width: 96, height: 42)
                            .surfaceCard(12)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button(action: onApply) {
                        Text("Apply chapters")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 150, height: 42)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.appPrimary))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(width: 440)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface).shadow(radius: 24))
        }
    }
}
