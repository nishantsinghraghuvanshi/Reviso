import Foundation
import UIKit

/// Cleans scan layout, not subject facts. The original upload remains unchanged.
enum StudyTextNormalizer {
    private static let cache = NSCache<NSString, NSString>()
    private static let wordCache = NSCache<NSString, NSString>()

    static func clean(_ text: String) -> String {
        if let cached = cache.object(forKey: text as NSString) { return cached as String }
        var value = text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: #"(?m)^\s*(?:Scanned (?:with|by) .+|Created with .+|Downloaded from .+|CamScanner|Adobe Scan|Microsoft Lens|Page \d+(?: of \d+)?)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?m)^\s*(?:[-–—]\s*)?\d{1,4}(?:\s*[-–—])?\s*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[|~^_]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\[\d{1,3}\]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"([a-z])\.([A-Z])"#, with: "$1. $2", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*[•●▪◦]\s*"#, with: "- ", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*[\"“”]+(?=\p{L})"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*Chapter\s*[:–-]\s*([^\n]+?)\.?\s*$"#, with: "# $1", options: [.regularExpression, .caseInsensitive])
        // Merge a split word only when its joined spelling occurs elsewhere in this same source.
        let words = Set(value.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        if let expression = try? NSRegularExpression(pattern: #"\b(\p{L}{2,})[ -]+(\p{L}{3,})\b"#) {
            let original = value
            for match in expression.matches(in: original, range: NSRange(original.startIndex..<original.endIndex, in: original)).reversed() {
                guard let first = Range(match.range(at: 1), in: original), let second = Range(match.range(at: 2), in: original),
                      let whole = Range(match.range, in: value) else { continue }
                let joined = String(original[first]) + String(original[second])
                if words.contains(joined.lowercased()) { value.replaceSubrange(whole, with: joined) }
            }
        }
        value = correctSpelling(value)
        cache.countLimit = 64
        cache.totalCostLimit = 8 * 1024 * 1024
        cache.setObject(value as NSString, forKey: text as NSString, cost: value.utf8.count)
        return value
    }

    static func sentence(_ text: String) -> String {
        text.replacingOccurrences(of: #"^\s*(?:[-•*]+\s*|\d+[.)]\s+)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\"“”"))
    }

    static func supports(_ phrase: String, in text: String) -> Bool {
        DocumentTopicExtractor.isGrounded(phrase, in: text)
            || DocumentTopicExtractor.isGrounded(phrase, in: clean(text))
    }

    private static func correctSpelling(_ text: String) -> String {
        let spellLanguages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        guard !spellLanguages.isEmpty,
              let expression = try? NSRegularExpression(pattern: #"\b[A-Za-z]{6,}\b"#) else { return text }
        let protected = Set(text.components(separatedBy: .newlines).filter { $0.hasPrefix("#") }
            .flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) })
        let headingWords = Set(text.components(separatedBy: .newlines).compactMap { line -> String? in
            let label = line.components(separatedBy: ":").first ?? ""
            guard line.contains(":"), label.count <= 70, label.split(whereSeparator: \.isWhitespace).count <= 6,
                  label.first?.isUppercase == true else { return nil }
            return label
        }.flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) })
        let lexiconKey = headingWords.sorted().joined(separator: "|")
        wordCache.countLimit = 2048
        let checker = UITextChecker()
        var result = text
        for match in expression.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).reversed() {
            guard let range = Range(match.range, in: text), let target = Range(match.range, in: result) else { continue }
            let original = String(text[range]), token = original.lowercased()
            let cacheKey = (lexiconKey + ":" + token) as NSString
            guard !protected.contains(token), original != original.uppercased() else { continue }
            let replacement: String
            if let cached = wordCache.object(forKey: cacheKey) { replacement = cached as String }
            else {
                let wordRange = NSRange(location: 0, length: token.utf16.count)
                let misspelled = spellLanguages.allSatisfy { lang in
                    checker.rangeOfMisspelledWord(in: token, range: wordRange, startingAt: 0, wrap: false, language: lang).location != NSNotFound
                }
                let guesses = misspelled ? (checker.guesses(forWordRange: wordRange, in: token, language: spellLanguages[0]) ?? []) : []
                let nearby = guesses.filter { $0.allSatisfy(\.isLetter) && editDistance(token, $0.lowercased()) <= (token.count >= 9 ? 2 : 1) }
                // Ambiguous words and names remain unchanged; never guess at a technical fact.
                let sourceSpellings = headingWords.filter { $0 != token && $0.count >= 6 && editDistance(token, $0) <= (token.count >= 9 ? 2 : 1) }
                if misspelled, sourceSpellings.count == 1 { replacement = sourceSpellings.first! }
                else { replacement = nearby.count == 1 ? nearby[0].lowercased() : token }
                wordCache.setObject(replacement as NSString, forKey: cacheKey)
            }
            if replacement != token {
                let value = original.first?.isUppercase == true ? replacement.prefix(1).uppercased() + replacement.dropFirst() : replacement
                result.replaceSubrange(target, with: value)
            }
        }
        return result
    }

    private static func editDistance(_ first: String, _ second: String) -> Int {
        let a = Array(first), b = Array(second)
        var previous = Array(0...b.count)
        for (i, left) in a.enumerated() {
            var row = [i + 1]
            for (j, right) in b.enumerated() { row.append(min(previous[j + 1] + 1, row[j] + 1, previous[j] + (left == right ? 0 : 1))) }
            previous = row
        }
        return previous.last ?? 0
    }
}
