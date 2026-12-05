import SwiftUI

struct ChooseTopicsOverlay: View {
    @Environment(AppStore.self) private var store
    let chapters: [ChapterItem]
    @Binding var selection: Set<String>
    let onApply: () -> Void
    let onDismiss: () -> Void

    private func topicIDs(for chapter: ChapterItem) -> [String] {
        DocumentTopicExtractor.uniqueTopics(store.notes(forChapter: chapter.id).flatMap(\.detectedTopics))
            .map { chapter.id + "::" + $0 }
    }

    private var allTopicIDs: [String] { chapters.flatMap(topicIDs(for:)) }

    private var allSelected: Bool {
        let all = allTopicIDs
        return !all.isEmpty && all.allSatisfy(selection.contains)
    }

    private func toggleAll(_ ids: [String]) {
        if ids.allSatisfy(selection.contains) { ids.forEach { selection.remove($0) } }
        else { ids.forEach { selection.insert($0) } }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.32).ignoresSafeArea().onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Choose topics")
                            .font(.appHeading(.bold))
                            .foregroundStyle(Color.appHeading)
                        Text("Select multiple topics across chapters.")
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
                    Text("Pick any combination of topics.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.appBody)
                    Spacer(minLength: 8)
                    Button { toggleAll(allTopicIDs) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: allSelected ? "checkmark.square.fill" : "square")
                                .font(.system(size: 15))
                            Text(allSelected ? "Deselect all topics" : "Select all topics")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .foregroundStyle(Color.appPrimaryDeep)
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(Capsule().fill(Color.appPrimaryTint))
                    }
                    .buttonStyle(.plain)
                    .disabled(allTopicIDs.isEmpty)
                    .accessibilityIdentifier("select-all-topics")
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(chapters.filter { !topicIDs(for: $0).isEmpty }) { chapter in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(chapter.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(Color.appPrimary)
                                    Spacer()
                                    let ids = topicIDs(for: chapter)
                                    if chapters.filter({ !topicIDs(for: $0).isEmpty }).count > 1, ids.count > 1 {
                                        Button(ids.allSatisfy(selection.contains) ? "Deselect chapter" : "Select chapter") { toggleAll(ids) }
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(Color.appPrimaryDeep)
                                            .buttonStyle(.plain)
                                    }
                                }

                                ForEach(DocumentTopicExtractor.uniqueTopics(store.notes(forChapter: chapter.id).flatMap(\.detectedTopics)), id: \.self) { topic in
                                    let topicID = chapter.id + "::" + topic
                                    let isChecked = selection.contains(topicID)
                                    Button {
                                        if isChecked {
                                            selection.remove(topicID)
                                        } else {
                                            selection.insert(topicID)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                                .font(.system(size: 17))
                                                .foregroundStyle(Color.appPrimary)
                                            Text(topic)
                                                .font(.appCaption(.medium))
                                                .foregroundStyle(Color.appHeading)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 10)
                                        .frame(height: 44)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(isChecked ? Color.appPrimaryTint : Color.appSurface))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.appBorder, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 380)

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
                        Text("Apply topics")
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
