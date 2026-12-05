import Foundation
import SwiftUI

extension AppStore {


    func openLibraryRoot() {
        voiceTargetSubjectID = nil
        voiceTargetBook = nil
        voiceTargetChapter = nil
        voiceTargetWorkspaceTab = nil
        voiceSelectedTopicID = nil
        voiceSelectedTopicTitle = nil
        selectedTab = .library
        voiceNavigationNonce = UUID()
        libraryRootNonce = UUID()
    }

    func triggerVoiceHome() {
        selectedTab = .home
        voiceTargetBook = nil
        voiceTargetChapter = nil
        voiceNavigationNonce = UUID()
    }

    func triggerVoiceBackNavigation() {
        voiceBackNonce = UUID()
    }

    func triggerVoiceOpenProfile() {
        voiceProfileNonce = UUID()
    }

    func openVoiceSubject(_ subject: SubjectItem) {
        selectedTab = .library
        voiceTargetSubjectID = subject.id
        voiceTargetBook = nil
        voiceTargetChapter = nil
        voiceTargetWorkspaceTab = nil
        voiceSelectedTopicID = nil
        voiceSelectedTopicTitle = nil
        voiceNavigationNonce = UUID()
    }

    func openVoiceBook(matching query: String) -> Bool {
        for subject in activeSubjects {
            if let book = books(for: subject).first(where: {
                $0.disciplineTitle.lowercased().contains(query) ||
                $0.bookTitle.lowercased().contains(query)
            }) {
                selectedTab = .library
                voiceTargetSubjectID = subject.id
                voiceTargetBook = book
                voiceTargetChapter = nil
                voiceNavigationNonce = UUID()
                return true
            }
        }
        return false
    }

    func openChapterByNumber(_ number: Int) -> Bool {
        if let activeBook = voiceTargetBook,
           let ch = activeBook.chapters.first(where: { $0.number == number }) {
            selectedTab = .library
            voiceTargetChapter = ch
            voiceNavigationNonce = UUID()
            return true
        }
        let subjects = activeSubjects.filter { $0.id == voiceTargetSubjectID }
            + activeSubjects.filter { $0.id != voiceTargetSubjectID }
        for subject in subjects {
            for book in books(for: subject) {
                if let ch = book.chapters.first(where: { $0.number == number }) {
                    selectedTab = .library
                    voiceTargetSubjectID = subject.id
                    voiceTargetBook = book
                    voiceTargetChapter = ch
                    voiceNavigationNonce = UUID()
                    return true
                }
            }
        }
        return false
    }

    func openVoiceChapter(matching query: String) -> ChapterItem? {
        for subject in activeSubjects {
            for book in books(for: subject) {
                if let ch = book.chapters.first(where: { $0.title.lowercased().contains(query) }) {
                    selectedTab = .library
                    voiceTargetSubjectID = subject.id
                    voiceTargetBook = book
                    voiceTargetChapter = ch
                    voiceNavigationNonce = UUID()
                    return ch
                }
            }
        }
        return nil
    }

    func openVoiceTopic(matching query: String) -> (topicTitle: String, chapterTitle: String)? {
        let lower = query.lowercased()
        // First search chapters matching directly (e.g. "Photosynthesis")
        for subject in activeSubjects {
            for book in books(for: subject) {
                if let ch = book.chapters.first(where: { $0.title.lowercased().contains(lower) || lower.contains($0.title.lowercased()) }) {
                    selectedTab = .library
                    voiceTargetSubjectID = subject.id
                    voiceTargetBook = book
                    voiceTargetChapter = ch
                    voiceTargetWorkspaceTab = .notes
                    voiceSelectedTopicID = ch.topics.first?.id
                    voiceSelectedTopicTitle = ch.topics.first?.title ?? ch.title
                    voiceNavigationNonce = UUID()
                    return (ch.title, ch.title)
                }
                for ch in book.chapters {
                    if let topic = ch.topics.first(where: { $0.title.lowercased().contains(lower) || lower.contains($0.title.lowercased()) }) {
                        selectedTab = .library
                        voiceTargetSubjectID = subject.id
                        voiceTargetBook = book
                        voiceTargetChapter = ch
                        voiceTargetWorkspaceTab = .notes
                        voiceSelectedTopicID = topic.id
                        voiceSelectedTopicTitle = topic.title
                        voiceNavigationNonce = UUID()
                        return (topic.title, ch.title)
                    }
                }
            }
        }
        return nil
    }

    func resolvePracticeTarget(query: String?) -> (subjectID: String?, chapterID: String?, chapterTitle: String?) {
        guard let q = query?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !q.isEmpty else {
            return (voicePracticeSubjectID ?? voiceTargetSubjectID, voicePracticeChapterID ?? voiceTargetChapter?.id, voiceTargetChapter?.title)
        }
        if let subj = activeSubjects.first(where: { $0.name.lowercased().contains(q) }) {
            let firstChapter = books(for: subj).first?.chapters.first
            return (subj.id, firstChapter?.id, firstChapter?.title)
        }
        for subj in activeSubjects {
            for book in books(for: subj) {
                if let ch = book.chapters.first(where: { $0.title.lowercased().contains(q) || q.contains($0.title.lowercased()) }) {
                    return (subj.id, ch.id, ch.title)
                }
                for ch in book.chapters {
                    if ch.topics.contains(where: { $0.title.lowercased().contains(q) || q.contains($0.title.lowercased()) }) {
                        return (subj.id, ch.id, ch.title)
                    }
                }
            }
        }
        return (voiceTargetSubjectID, voiceTargetChapter?.id, voiceTargetChapter?.title)
    }

    func triggerVoicePracticeLaunch(
        format: PracticeFormat,
        subjectID: String?,
        chapterID: String?,
        topicQuery: String? = nil,
        questionCount: Int = 5,
        isOral: Bool = false,
        harder: Bool = false
    ) {
        selectedTab = .practice
        voicePracticeFormat = format
        voicePracticeSubjectID = subjectID
        voicePracticeChapterID = chapterID
        voicePracticeTopicQuery = topicQuery
        voicePracticeQuestionCount = questionCount
        voicePracticeOralQuiz = isOral
        voicePracticeHarderQuiz = harder
        voicePracticeLaunchNonce = UUID()
    }


}
