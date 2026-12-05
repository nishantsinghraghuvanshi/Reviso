import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Retrieval over the student's own notes

struct NotePassage: Identifiable, Hashable {
    let id: Int
    let text: String
    let heading: String
    let page: Int?
    var label: String { page.map { "\(heading) · p.\($0)" } ?? heading }
}

/// Finds the passages of a chapter that answer a question (BM25 over sentence pairs, with section headings as a bonus).
enum NotesRetriever {
    private static let questionWords: Set<String> = [
        "what", "why", "how", "explain", "tell", "about", "give", "please", "can", "could", "does", "mean", "means", "work", "works",
        "important", "importance", "matter", "matters", "example", "examples", "simple", "simpler", "simply", "more", "deeper",
        "detail", "details", "again", "else", "also", "you", "your", "want", "know", "understand", "step", "describe", "difference"
    ]
    private static let deictic: Set<String> = ["it", "this", "that", "they", "them", "those", "these", "its", "there"]

    /// Light suffix stripping so "stomata"/"stoma", "respires"/"respiration" and plurals meet.
    static func stem(_ word: String) -> String {
        var w = word.lowercased()
        for suffix in ["ation", "ations", "ing", "ies", "es", "ed", "s"] where w.count > suffix.count + 3 && w.hasSuffix(suffix) {
            w = String(w.dropLast(suffix.count)); if suffix == "ies" { w += "y" }
            break
        }
        return w
    }

    static func terms(_ text: String, keepQuestionWords: Bool = true) -> [String] {
        MindMapDocumentUnderstanding.key(text).split(separator: " ").map(String.init)
            .filter { $0.count > 2 && !MindMapDocumentUnderstanding.tokens($0).isEmpty && (keepQuestionWords || !questionWords.contains($0)) }
            .map(stem)
    }

    static func passages(from text: String, chapterTitle: String) -> [NotePassage] {
        let document = MindMapDocumentUnderstanding.read(text, title: chapterTitle, chapterTitle: chapterTitle)
        var result: [NotePassage] = []
        for section in document.sections where !section.paragraphs.isEmpty {
            let heading = section.title == "Source notes" ? chapterTitle : section.title
            let sentences = IntelligentMindMapService.splitSentences(section.paragraphs)
                .filter { $0.count >= 20 || MindMapDocumentUnderstanding.isFormula($0) }
            var index = 0
            while index < sentences.count {
                // Two sentences per passage keep the explanation together without drowning the match.
                let window = sentences[index..<min(index + 2, sentences.count)].joined(separator: " ")
                result.append(NotePassage(id: result.count, text: window, heading: heading, page: section.page))
                index += 2
            }
        }
        return result
    }

    /// A follow-up like "why?" or "give an example" is searched together with the topic and the previous question.
    static func contextualQuery(_ question: String, topic: String?, previous: String?) -> String {
        let own = terms(question, keepQuestionWords: false)
        let words = Set(MindMapDocumentUnderstanding.key(question).split(separator: " ").map(String.init))
        guard own.count <= 1 || !words.isDisjoint(with: deictic) else { return question }
        return [question, previous, topic].compactMap { $0 }.joined(separator: " ")
    }

    struct Match { let passage: NotePassage; let score: Double }

    /// Matches in order of relevance, plus how much of the question the notes cover (0...1).
    static func search(_ query: String, in passages: [NotePassage], limit: Int = 4) -> (matches: [Match], coverage: Double) {
        let queryTerms = Array(Set(terms(query, keepQuestionWords: false)))
        guard !queryTerms.isEmpty, !passages.isEmpty else { return ([], 0) }
        let docs = passages.map { terms($0.text) }
        let headings = passages.map { Set(terms($0.heading)) }
        let n = Double(docs.count), averageLength = max(1, Double(docs.reduce(0) { $0 + $1.count }) / n)
        var documentFrequency: [String: Int] = [:]
        for doc in docs { for term in Set(doc) { documentFrequency[term, default: 0] += 1 } }
        let k1 = 1.4, b = 0.75
        var idf: [String: Double] = [:]
        for term in queryTerms {
            let df = Double(documentFrequency[term] ?? 0)
            idf[term] = df > 0 ? log(1 + (n - df + 0.5) / (df + 0.5)) : 0
        }
        func score(_ index: Int) -> Double {
            var total = 0.0
            let length = Double(docs[index].count)
            for term in queryTerms {
                let weight = idf[term] ?? 0
                if weight == 0 { continue }
                let tf = Double(docs[index].filter { $0 == term }.count)
                let norm = tf + k1 * (1 - b + b * length / averageLength)
                total += weight * (tf * (k1 + 1)) / norm
                if headings[index].contains(term) { total += weight * 0.6 }
            }
            return total
        }
        var scored: [Match] = []
        for index in passages.indices {
            let value = score(index)
            if value > 0 { scored.append(Match(passage: passages[index], score: value)) }
        }
        scored.sort { $0.score == $1.score ? $0.passage.id < $1.passage.id : $0.score > $1.score }
        let top = Set(scored.prefix(3).flatMap { terms($0.passage.text) + terms($0.passage.heading) })
        let covered = Double(queryTerms.filter { top.contains($0) }.count) / Double(queryTerms.count)
        return (Array(scored.prefix(limit)), covered)
    }
}

// MARK: - A conversation about one chapter

struct DeepChatAnswer: Equatable {
    enum Mode: Equatable { case fromNotes, notCovered, beyondNotes }
    var text: String
    var mode: Mode
    var sources: [String]
    var followUps: [String]
    var usedAppleIntelligence: Bool = false
}

/// Deep chat keeps its own memory: what was asked, which passages were already used, so "go deeper" brings new material
/// instead of repeating itself. Answers come from the student's notes; going beyond them is opt-in and labelled.
final class DeepChatSession {
    enum Kind { case explain, example, simpler, why, deeper, recap }

    let topic: String
    private let passages: [NotePassage]
    private(set) var turns: [(question: String, answer: String)] = []
    private var shown = Set<Int>()
    private var lastKind: Kind = .explain
    private var languageSession: Any?
    /// Off in tests so the extractive path is deterministic; on by default wherever Apple Intelligence is available.
    var usesLanguageModel = true

    init(topic: String, notes: String, chapterTitle: String) {
        self.topic = topic
        self.passages = NotesRetriever.passages(from: notes, chapterTitle: chapterTitle)
    }

    static func kind(of question: String) -> Kind {
        let q = question.lowercased()
        if q.contains("example") || q.contains("for instance") || q.contains("real life") { return .example }
        if q.contains("simple") || q.contains("easier") || q.contains("don't understand") || q.contains("dont understand") || q.contains("eli5") { return .simpler }
        if q.hasPrefix("why") || q.contains("why does") || q.contains("why is") || q.contains("how come") || q.contains("matter") || q.contains("important") { return .why }
        if q.contains("deeper") || q.contains("more detail") || q.contains("step by step") || q.contains("go on") || q.contains("tell me more") || q == "more" || q.contains("continue") { return .deeper }
        if q.contains("recap") || q.contains("summar") || q.contains("so far") { return .recap }
        return .explain
    }

    static func wantsBeyondNotes(_ question: String) -> Bool {
        let q = question.lowercased()
        return ["beyond my notes", "outside my notes", "beyond the notes", "explain generally", "general explanation", "not in my notes"].contains { q.contains($0) }
    }

    func respond(to question: String, allowGeneral: Bool = false) async -> DeepChatAnswer {
        let kind = Self.kind(of: question)
        let query = NotesRetriever.contextualQuery(question, topic: topic, previous: turns.last?.question)
        let found = NotesRetriever.search(query, in: passages, limit: 6)
        let covered = !found.matches.isEmpty && found.coverage >= 0.5

        if canGoBeyondNotes(allowGeneral) {
            if usesLanguageModel, let general = await generalAnswer(question) {
                record(question, general.text); return general
            }
        }
        guard covered || kind == .recap else {
            let text = "Your notes don't cover that yet. Add notes about it in Library, or say \"go beyond my notes\" for a general explanation."
                + (AppleIntelligenceService.isAppleIntelligenceAvailable ? "" : " (A general explanation needs Apple Intelligence on this iPad.)")
            record(question, text)
            return DeepChatAnswer(text: text, mode: .notCovered, sources: [], followUps: ["Go beyond my notes", "Flashcards for \(topic)"])
        }

        let chosen = choose(kind: kind, matches: found.matches)
        chosen.forEach { shown.insert($0.id) }
        lastKind = kind
        if usesLanguageModel, let ai = await composeWithModel(question: question, kind: kind, passages: chosen) {
            record(question, ai.text); return ai
        }
        let text = Self.compose(kind: kind, topic: topic, chosen: chosen, previousAnswers: turns.map(\.answer), exhausted: chosen.isEmpty)
        record(question, text)
        return DeepChatAnswer(text: text, mode: .fromNotes, sources: Array(Set(chosen.map(\.label))).sorted(), followUps: followUps(after: kind))
    }

    /// Runs `operation`, giving up (nil) after `seconds` so a slow model falls back to the notes instead of leaving silence.
    static func withTimeout<T: Sendable>(seconds: Double, _ operation: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func canGoBeyondNotes(_ flag: Bool) -> Bool { flag && AppleIntelligenceService.isAppleIntelligenceAvailable }

    private func record(_ question: String, _ answer: String) { turns.append((question, answer)) }

    private func followUps(after kind: Kind) -> [String] {
        var options = ["Go deeper", "Give an example", "Explain it simply", "Why does this matter?"]
        switch kind {
        case .deeper: options.removeAll { $0 == "Go deeper" }
        case .example: options.removeAll { $0 == "Give an example" }
        case .simpler: options.removeAll { $0 == "Explain it simply" }
        case .why: options.removeAll { $0 == "Why does this matter?" }
        default: break
        }
        return Array(options.prefix(3)) + ["Quiz me on \(topic)"]
    }

    /// Picks the passages that fit the kind of question; "deeper" prefers material not shown yet.
    private func choose(kind: Kind, matches: [NotesRetriever.Match]) -> [NotePassage] {
        // Passages far weaker than the best match only add noise (and drag a model answer off topic).
        let top = matches.first?.score ?? 0
        let ranked = matches.filter { $0.score >= top * 0.45 }.map(\.passage)
        func has(_ passage: NotePassage, _ pattern: String) -> Bool { passage.text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        switch kind {
        case .example:
            return Array(ranked.filter { has($0, #"\b(?:for example|such as|e\.g\.|for instance)\b"#) }.prefix(2))
        case .why:
            let causal = ranked.filter { has($0, #"\b(?:because|so that|in order to|therefore|due to|as a result|which is why|helps?|needed|essential)\b"#) }
            return Array((causal.isEmpty ? ranked : causal).prefix(2))
        case .simpler:
            return Array(ranked.prefix(3).sorted { $0.text.count < $1.text.count }.prefix(1))
        case .deeper:
            return Array(ranked.filter { !shown.contains($0.id) }.prefix(2))
        case .recap:
            return Array(passages.filter { shown.contains($0.id) }.prefix(3))
        case .explain:
            // A follow-up about the same fact ("where does it happen?") needs the passage already used, so no unseen filter here.
            return Array(ranked.prefix(2))
        }
    }

    /// Extractive reply written as a conversation. Used on devices without Apple Intelligence and as the fallback.
    static func compose(kind: Kind, topic: String, chosen: [NotePassage], previousAnswers: [String], exhausted: Bool) -> String {
        guard !chosen.isEmpty else {
            switch kind {
            case .example: return "Your notes don't give an example for \(topic). I can explain the idea itself, or quiz you on it."
            case .deeper: return "That's everything your notes say about \(topic). Want me to quiz you on it, or explain a different part?"
            default: return "I couldn't find more about that in your notes."
            }
        }
        let body = chosen.map(\.text).joined(separator: " ")
        switch kind {
        case .example: return "Here's an example from your notes. \(body)"
        case .why: return "Your notes explain it like this. \(body)"
        case .simpler: return "In short: \(body)"
        case .deeper: return "Going a little deeper. \(body)"
        case .recap: return "So far we've covered this. \(body)"
        case .explain: return previousAnswers.isEmpty ? "Here's what your notes say. \(body)" : "Adding to that. \(body)"
        }
    }

    // MARK: Apple Intelligence (optional)

    private func composeWithModel(question: String, kind: Kind, passages chosen: [NotePassage]) async -> DeepChatAnswer? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), AppleIntelligenceService.isAppleIntelligenceAvailable, !chosen.isEmpty {
            let session = (languageSession as? LanguageModelSession) ?? LanguageModelSession(instructions: """
                You are Buddy, a patient study tutor talking with a student. Answer ONLY from the NOTES you are given in each message. \
                Explain step by step in simple spoken English, in 3 to 5 sentences, with no lists, no markdown and no headings. \
                If the notes do not contain the answer, say so. End with one short question that checks understanding.
                """)
            languageSession = session
            let notes = chosen.map { "• [\($0.label)] \($0.text)" }.joined(separator: "\n")
            let prompt = "NOTES:\n\(notes)\n\nSTUDENT: \(question)"
            guard let reply = await Self.withTimeout(seconds: 12, { try? await session.respond(to: prompt) }) else { return nil }
            let text = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
            let support = ContentQuality.sourceSupport(of: text, sourceTokens: MindMapDocumentUnderstanding.tokens(notes + " " + question))
            // A tutor reply uses connecting words of its own, so the bar is lower than for quoted answers; below it, use the notes verbatim.
            guard !text.isEmpty, support >= 0.45 else { return nil }
            return DeepChatAnswer(text: text, mode: .fromNotes, sources: Array(Set(chosen.map(\.label))).sorted(),
                                  followUps: followUps(after: kind), usedAppleIntelligence: true)
        }
        #endif
        return nil
    }

    private func generalAnswer(_ question: String) async -> DeepChatAnswer? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), AppleIntelligenceService.isAppleIntelligenceAvailable {
            let session = LanguageModelSession(instructions: """
                You are Buddy, a study tutor. The student asked to go beyond their notes. Give a short, accurate explanation in simple spoken English, \
                3 to 5 sentences, no lists or markdown. Begin with "Beyond your notes:". If you are not sure, say so. Do not invent facts, dates or numbers.
                """)
            let generalPrompt = "Topic: \(topic). Question: \(question)"
            guard let reply = await Self.withTimeout(seconds: 12, { try? await session.respond(to: generalPrompt) }) else { return nil }
            let text = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return DeepChatAnswer(text: text + " This is a general explanation, not from your notes, so check it against your textbook.",
                                  mode: .beyondNotes, sources: [], followUps: ["Back to my notes", "Quiz me on \(topic)"], usedAppleIntelligence: true)
        }
        #endif
        return nil
    }
}
