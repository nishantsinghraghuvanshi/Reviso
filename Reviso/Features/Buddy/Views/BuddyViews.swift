import AVFoundation
import SwiftUI

// MARK: - What the student wants to do with a topic

enum TopicSessionKind {
    case flashcards, quiz, buddy
}

// MARK: - Subject, then topic

/// Two-step chooser used by "Study Next Topic" and by Buddy: pick a subject, then a topic.
struct RevisionPickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let onChoose: (TopicScheduleItem, TopicSessionKind) -> Void

    @State private var chosenSubjectID: String?

    private struct SubjectRow: Identifiable { let subject: SubjectItem; let due: Int; let total: Int; var id: String { subject.id } }

    private var usable: [TopicScheduleItem] { store.topicSchedules.filter { store.hasImportedMaterial(forChapter: $0.chapterID) } }

    private var subjectRows: [SubjectRow] {
        let endOfToday = Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return store.activeSubjects.compactMap { subject in
            let topics = usable.filter { $0.subjectID == subject.id }
            guard !topics.isEmpty else { return nil }
            return SubjectRow(subject: subject, due: topics.filter { $0.nextReviewAt <= endOfToday }.count, total: topics.count)
        }.sorted { $0.due > $1.due }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if chosenSubjectID != nil && subjectRows.count > 1 {
                RevisoBackButton(label: "Back to subjects") { chosenSubjectID = nil }
            }
            header
            Group {
                if let id = chosenSubjectID, let row = subjectRows.first(where: { $0.id == id }) {
                    topicList(for: row)
                } else {
                    subjectList
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.appSurface.ignoresSafeArea())
        .onAppear { if subjectRows.count == 1 { chosenSubjectID = subjectRows.first?.id } }
    }

    /// Figma "Sheet header": bold title on the left, round close button on the right.
    private var header: some View {
        HStack(spacing: 12) {
            Text(headerTitle).font(.system(size: 22, weight: .bold)).foregroundStyle(Color.appHeading)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.appCaption(.semibold))
                    .foregroundStyle(Color.appHeading)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.appSurfaceSecondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    private var headerTitle: String {
        if let id = chosenSubjectID, let row = subjectRows.first(where: { $0.id == id }) { return row.subject.name }
        return "Study next topic"
    }

    private var subjectList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Which subject?").font(.system(size: 22, weight: .bold)).foregroundStyle(Color.appHeading)
                if subjectRows.isEmpty {
                    Text("No topics yet. Import notes in Library and Reviso will schedule their revision.")
                        .font(.system(size: 14)).foregroundStyle(Color.appSecondaryText)
                }
                ForEach(subjectRows) { row in
                    Button { chosenSubjectID = row.id } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.subject.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.appHeading)
                                Text("\(row.total) \(row.total == 1 ? "topic" : "topics")").font(.system(size: 12.5)).foregroundStyle(Color.appSecondaryText)
                            }
                            Spacer()
                            if row.due > 0 { pill("\(row.due) due today", filled: true) } else { pill("Up to date", filled: false) }
                            Image(systemName: "chevron.right").font(.appCaption(.semibold)).foregroundStyle(Color.appSecondaryText)
                        }
                        .padding(16)
                        .surfaceCard(16)
                    }
                    .buttonStyle(.plain)
                }
            }
            
        }
    }

    private func topicList(for row: SubjectRow) -> some View {
        let endOfToday = Calendar.current.date(byAdding: DateComponents(day: 1, second: -1), to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let topics = usable.filter { $0.subjectID == row.id }.sorted { $0.nextReviewAt < $1.nextReviewAt }
        let due = topics.filter { $0.nextReviewAt <= endOfToday }
        let later = topics.filter { $0.nextReviewAt > endOfToday }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !due.isEmpty { section("Due today", due) }
                if !later.isEmpty { section(due.isEmpty ? "Practice early" : "Coming up", later) }
            }
            
        }
    }

    private func section(_ title: String, _ items: [TopicScheduleItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.appCaption(.bold)).foregroundStyle(Color.appSecondaryText)
            ForEach(items) { item in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.topicTitle).font(.appBodyLarge(.bold)).foregroundStyle(Color.appHeading)
                        Text("\(item.chapterTitle)\(item.lastRecallScore.map { " · Last recall \($0)%" } ?? "")")
                            .font(.system(size: 12)).foregroundStyle(Color.appSecondaryText)
                    }
                    Spacer()
                    action("Study →", filled: true) { onChoose(item, .flashcards) }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.appSurfaceSecondary))
            }
        }
    }

    private func action(_ title: String, filled: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(filled ? Color.white : Color.appPrimaryDeep)
                .padding(.horizontal, 14).frame(height: 32)
                .background(Capsule().fill(filled ? Color.appPrimaryDeep : Color.appPrimaryTint))
        }
        .buttonStyle(.plain)
    }

    private func pill(_ text: String, filled: Bool) -> some View {
        Text(text).font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(filled ? Color.white : Color.appPrimaryDeep)
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(filled ? Color.appPrimaryDeep : Color.appPrimaryTint))
    }
}


// MARK: - Small bar for a voice-driven session (Buddy itself lives on Home only)

struct BuddySessionBar: View {
    @Environment(VoiceAssistantManager.self) private var voice

    private var status: String {
        if let notice = voice.micUnavailableNotice { return notice }
        if voice.isSpeaking { return "Buddy is speaking…" }
        if voice.isListening { return "Listening. Answer out loud." }
        return "Voice paused"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: voice.isListening ? "waveform" : (voice.isSpeaking ? "speaker.wave.2.fill" : "mic.slash"))
                    .font(.appBody(.semibold)).foregroundStyle(Color.appPrimaryDeep)
                Text(status).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.appHeading).lineLimit(1)
                Spacer()
                Button {
                    if voice.isListening { voice.pauseListening() } else { voice.startListening() }
                } label: {
                    Image(systemName: voice.isListening ? "pause.fill" : "mic.fill").font(.appCaption(.bold))
                        .foregroundStyle(Color.appPrimaryDeep).frame(width: 30, height: 30)
                        .background(Circle().fill(Color.appPrimaryTint))
                }
                .buttonStyle(.plain).accessibilityLabel(voice.isListening ? "Pause listening" : "Resume listening")
                Button {
                    voice.stopListening(); voice.stopSpeaking()
                    voice.isContinuousMode = false
                    voice.isHUDExpanded = false
                } label: {
                    Text("End voice").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 30).background(Capsule().fill(Color.appPrimaryDeep))
                }
                .buttonStyle(.plain)
            }
            if voice.isListening, !voice.liveTranscript.isEmpty {
                Text("“\(voice.liveTranscript)”").font(.system(size: 12.5)).foregroundStyle(Color.appBody).lineLimit(2)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5) }
    }
}

extension View {
    /// Shows the small voice bar at the bottom while a voice-driven session is running.
    func buddyVoiceBar(active: Bool) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { if active { BuddySessionBar() } }
    }
}
