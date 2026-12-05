import SwiftUI

struct ChooseSubjectOverlay: View {
    let subjects: [SubjectItem]
    let selectedID: String?
    let onSelect: (SubjectItem) -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.32).ignoresSafeArea().onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Choose subject")
                            .font(.appHeading(.bold))
                            .foregroundStyle(Color.appHeading)
                        Text("Select one subject to browse its syllabus.")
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

                Divider().overlay(Color.appBorder)

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 10) {
                        ForEach(subjects) { subject in
                            let isSelected = subject.id == selectedID
                            Button {
                                onSelect(subject)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 17))
                                        .foregroundStyle(Color.appPrimary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(subject.name)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(Color.appHeading)
                                        Text(subject.subtitleSummary)
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.appSecondaryText)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.appCaption(.semibold))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 54)
                                .background(RoundedRectangle(cornerRadius: 12).fill(isSelected ? Color.appPrimaryTint : Color.appSurface))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.appBorder, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 320)

                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Text("Cancel")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.appBody)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .surfaceCard(12)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(width: 410)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface).shadow(radius: 24))
        }
    }
}
