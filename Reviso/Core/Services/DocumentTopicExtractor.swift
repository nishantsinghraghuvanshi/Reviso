import Foundation
import NaturalLanguage
import UIKit

/// Examines the whole document in bounded chunks, including the on-device fallback.
enum DocumentTopicExtractor {
    static func chunks(from text: String, maximumCharacters: Int = 4200) -> [String] {
        precondition(maximumCharacters > 0)
        var chunks: [String] = []
        var current = ""
        for line in text.components(separatedBy: .newlines) {
            if !current.isEmpty, current.count + line.count + 1 > maximumCharacters {
                chunks.append(current)
                current = ""
            }
            var remainder = line[...]
            while remainder.count > maximumCharacters {
                let end = remainder.index(remainder.startIndex, offsetBy: maximumCharacters)
                chunks.append(String(remainder[..<end]))
                remainder = remainder[end...]
            }
            if !remainder.isEmpty {
                current += (current.isEmpty ? "" : "\n") + remainder
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    static func uniqueTopics(_ topics: [String]) -> [String] {
        var seen = Set<String>()
        return topics.compactMap { topic in
            let title = cleanHeading(topic)
            let key = normalized(title)
            guard !key.isEmpty, title.contains(where: \.isLetter), seen.insert(key).inserted else { return nil }
            return title
        }
    }

    private static let ignoredHeadingKeys: Set<String> = [
        "contents", "table of contents", "index", "page", "exercise", "exercises",
        "note", "notes", "summary", "key points", "important", "important points",
        "remember", "hint", "tip", "aim", "observation", "conclusion",
        "materials required", "answer", "answers", "solution", "solutions",
        "question", "questions", "examples", "example", "ncert", "cbse",
        "camscanner", "adobe scan", "microsoft lens"
    ]

    private static let ignoredHeadingPrefixes = [
        "fig ", "figure ", "table ", "activity ", "diagram ", "page ",
        "question ", "answer ", "solution ", "scanned by ", "scanned with ", "downloaded from "
    ]

    static func headings(in text: String) -> [String] {
        headingsWithExplicitFlag(in: text).map(\.title)
    }

    // MARK: Readability gate (keeps OCR misreadings and note fragments out of the topic list)

    /// Lower-cased words that occur at least twice, plus any supplied terms such as the chapter title's words.
    /// A coined subject term ("stomata") is trusted once the notes themselves repeat it.
    static func repeatedTerms(in text: String, adding extra: [String] = []) -> Set<String> {
        var counts: [String: Int] = [:]
        for token in text.lowercased().split(whereSeparator: { !$0.isLetter }) where token.count >= 4 { counts[String(token), default: 0] += 1 }
        return Set(counts.filter { $0.value >= 2 }.keys).union(extra.flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) })
    }

    private static let smallWords: Set<String> = ["of", "in", "on", "to", "at", "by", "or", "vs", "an", "as", "is", "it", "no", "do", "if", "up", "us", "we"]

    /// True when a candidate topic reads like language: no stray symbols, mostly real words or trusted terms, few fragments.
    static func isReadableTopic(_ title: String, knownTerms: Set<String>, checker: UITextChecker) -> Bool {
        guard title.rangeOfCharacter(from: CharacterSet(charactersIn: "@#$%^*_=+<>[]{}|\\\"~`")) == nil else { return false }
        let tokens = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        let wordTokens = tokens.filter { $0.contains(where: \.isLetter) }
        guard !wordTokens.isEmpty else { return false }
        // Stray 1-2 letter fragments ("Mt", "Aa") are what misread handwriting looks like.
        let fragments = wordTokens.filter { $0.filter(\.isLetter).count <= 2 && !smallWords.contains($0.lowercased()) && $0.filter(\.isLetter).count == $0.count }
        guard fragments.count * 4 <= wordTokens.count, fragments.count <= 1 else { return false }
        let languages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        guard !languages.isEmpty else { return true }
        func isKnown(_ word: String) -> Bool {
            let lower = word.lowercased()
            if knownTerms.contains(lower) { return true }
            let range = NSRange(location: 0, length: lower.utf16.count)
            return languages.contains { checker.rangeOfMisspelledWord(in: lower, range: range, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
        }
        let long = wordTokens.filter { $0.filter(\.isLetter).count >= 3 && $0.allSatisfy(\.isLetter) }
        guard !long.isEmpty else { return wordTokens.count == 1 && wordTokens[0].count >= 2 }
        let valid = long.filter(isKnown).count
        return long.count <= 3 ? valid == long.count : Double(valid) / Double(long.count) >= 0.75
    }

    private static func headingsWithExplicitFlag(in text: String, knownTerms: Set<String> = []) -> [(title: String, explicit: Bool)] {
        let terms = knownTerms.union(repeatedTerms(in: text))
        let checker = UITextChecker()
        let candidates = text.components(separatedBy: .newlines).compactMap { raw -> (title: String, explicit: Bool)? in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = cleanHeading(line)
            let norm = normalized(title)
            let words = title.split(whereSeparator: \.isWhitespace)
            guard !words.isEmpty, words.count <= 12, title.count <= 120,
                  title.contains(where: \.isLetter),
                  !title.hasSuffix("."), !title.hasSuffix("?"), !title.hasSuffix("!"),
                  !ignoredHeadingKeys.contains(norm),
                  !ignoredHeadingPrefixes.contains(where: { norm.hasPrefix($0) }),
                  norm.range(of: #"^(?:q|ans)\s*\d+$"#, options: .regularExpression) == nil,
                  isReadableTopic(title, knownTerms: terms, checker: checker)
            else { return nil }

            let explicit = line.hasPrefix("#") || line.hasPrefix("**") || line.hasSuffix(":")
                || line.range(of: #"^\d+(?:\.\d+)*[.)]?\s+\p{L}"#, options: .regularExpression) != nil
            let capitalizedWords = words.filter { $0.first?.isUppercase == true }.count
            let titleCase = title.first?.isUppercase == true && capitalizedWords * 2 >= words.count
            return explicit || titleCase ? (title, explicit) : nil
        }
        var seen = Set<String>()
        return candidates.filter { item in
            let key = normalized(item.title)
            return !key.isEmpty && item.title.contains(where: \.isLetter) && seen.insert(key).inserted
        }
    }

    static func topics(in text: String, knownTerms: Set<String> = []) -> [String] {
        let terms = knownTerms.union(repeatedTerms(in: text))
        let checker = UITextChecker()
        let detected = headingsWithExplicitFlag(in: text, knownTerms: terms)
        let titles = detected.map(\.title)
        if !titles.isEmpty && (titles.count >= 2 || detected.contains(where: \.explicit) || text.count <= 800) {
            return titles
        }

        // Definitions provide useful source phrases even when lexical models aren't installed.
        let pattern = #"(?:^|[.!?]\s+|\n)\s*([\p{L}][\p{L}\p{N} \t()–-]{1,80}?)\s+(?:is|are|means|refers to|describes|involves|consists of|absorbs|produces|occurs)\b"#
        let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let ignoredSubjects: Set<String> = [
            "this", "it", "these", "they", "we", "there", "this paragraph", "this chapter",
            "the above", "following", "note", "example", "figure", "activity", "question", "answer"
        ]
        let definitions = (expression?.matches(in: text, range: fullRange) ?? []).compactMap { match -> String? in
            guard let range = Range(match.range(at: 1), in: text) else { return nil }
            let title = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.split(whereSeparator: \.isWhitespace).count <= 8,
                  !ignoredSubjects.contains(normalized(title)),
                  isReadableTopic(title, knownTerms: terms, checker: checker) else { return nil }
            return title
        }

        // Heading-free notes still get analyzed throughout the file, not just its opening paragraph.
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var phrases: [(title: String, key: String)] = []
        var phrase: [String] = []
        var lastWasNoun = false
        func finishPhrase() {
            if lastWasNoun, !phrase.isEmpty {
                let title = phrase.joined(separator: " ")
                if title.count > 3 { phrases.append((title, normalized(title))) }
            }
            phrase = []
            lastWasNoun = false
        }
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitWhitespace]) { tag, range in
            if tag == .noun || tag == .adjective {
                if phrase.count == 4 { finishPhrase() }
                phrase.append(String(text[range]))
                lastWasNoun = tag == .noun
            } else {
                finishPhrase()
            }
            return true
        }
        finishPhrase()
        var frequencies: [String: Int] = [:]
        var firstPositions: [String: Int] = [:]
        for (index, phrase) in phrases.enumerated() {
            frequencies[phrase.key, default: 0] += 1
            if firstPositions[phrase.key] == nil { firstPositions[phrase.key] = index }
        }
        let wordCount = text.split(whereSeparator: \.isWhitespace).count
        let targetCount = max(1, (wordCount + 119) / 120)
        let ranked = frequencies.keys.sorted {
            if frequencies[$0] == frequencies[$1] { return firstPositions[$0, default: 0] < firstPositions[$1, default: 0] }
            return frequencies[$0, default: 0] > frequencies[$1, default: 0]
        }
        let fillerPhrases: Set<String> = [
            "other organisms", "many ways", "different types", "same time",
            "next page", "first step", "second step", "large number", "small amount"
        ]
        let selected = Set(ranked.filter { !fillerPhrases.contains($0) }
            .filter { key in phrases.first(where: { $0.key == key }).map { isReadableTopic($0.title, knownTerms: terms, checker: checker) } ?? false }
            .prefix(targetCount))
        return uniqueTopics(titles + definitions + phrases.filter { selected.contains($0.key) }.map(\.title))
    }

    static func isGrounded(_ topic: String, in text: String) -> Bool {
        let key = normalized(cleanHeading(topic))
        return !key.isEmpty && (" " + normalized(text) + " ").contains(" " + key + " ")
    }

    private static func cleanHeading(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^(?:#{1,6}\s*|\d+(?:\.\d+)*[.)]?\s+|[-•*]+\s*|Topic\s*\d*\s*[:\-]\s*|(?:imp|important|imp\.|nb|n\.b\.|def|definition|ex|eg|e\.g\.|note)\s*[:\-]\s*)"#,
                                  with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s*\.{2,}\s*\d+\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ":-*# \t"))
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
