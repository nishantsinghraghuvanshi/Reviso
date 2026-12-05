import Foundation
import UIKit

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Repairs recognition errors that are typical for handwriting: split words ("ener gy"), merged words ("foodusing"),
/// and near-miss spellings ("Mitochonaria"). It corrects reading mistakes only and never adds content:
/// - Step 1 is deterministic (dictionary + the chapter's own vocabulary).
/// - Step 2 asks the on-device model, when available, to fix what is left. Every changed line must stay close to what Vision read,
///   so the model cannot rewrite, summarise or invent.
enum HandwritingTextRepair {
    static func repair(_ text: String, vocabulary: [String] = []) async -> String {
        let lexical = repairWords(text, vocabulary: vocabulary)
        if let refined = await refineWithModel(lexical, vocabulary: vocabulary) { return refined }
        return lexical
    }

    // MARK: Deterministic repair (pure; unit-testable)

    private final class Lexicon {
        let checker = UITextChecker()
        let languages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        let vocabulary: Set<String>
        var cache: [String: Bool] = [:]
        init(vocabulary: Set<String>) { self.vocabulary = vocabulary }
        func known(_ word: String) -> Bool {
            if vocabulary.contains(word) { return true }
            if let hit = cache[word] { return hit }
            let range = NSRange(location: 0, length: word.utf16.count)
            let result = languages.contains { checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
            cache[word] = result
            return result
        }
        func guesses(_ word: String) -> [String] {
            guard let language = languages.first else { return [] }
            return checker.guesses(forWordRange: NSRange(location: 0, length: word.utf16.count), in: word, language: language) ?? []
        }
    }

    static func repairWords(_ text: String, vocabulary: [String] = []) -> String {
        var terms = Set(vocabulary.map { $0.lowercased() }.filter { $0.count >= 4 })
        let lexicon = Lexicon(vocabulary: terms)
        // Words the page itself spells correctly (6+ letters) anchor corrections of their own misreadings.
        let pageWords = text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        for word in Set(pageWords) where word.count >= 6 && lexicon.known(word) { terms.insert(word) }
        let anchors = terms.sorted()

        return text.components(separatedBy: "\n").map { line in
            let letters = line.filter(\.isLetter).count
            // Formulas, tables of numbers and symbol-heavy lines are left exactly as read.
            guard letters >= 4, Double(letters) / Double(max(line.count, 1)) > 0.55,
                  !line.contains("="), !line.contains("→"), !line.contains("->") else { return line }
            return repairLine(line, lexicon: lexicon, anchors: anchors)
        }.joined(separator: "\n")
    }

    private static func repairLine(_ line: String, lexicon: Lexicon, anchors: [String]) -> String {
        var tokens = line.split(separator: " ").map(String.init)

        // 1. Rejoin fragments: "ener gy" -> "energy", "St oma ta" -> "Stomata".
        var merged: [String] = []
        var i = 0
        while i < tokens.count {
            var done = false
            for span in [3, 2] where i + span <= tokens.count {
                let parts = Array(tokens[i..<(i + span)])
                guard parts.allSatisfy({ $0.allSatisfy { $0.isLetter || ".,;:!?".contains($0) } }),
                      parts.dropLast().allSatisfy({ $0.allSatisfy(\.isLetter) }) else { continue }
                let core = parts.map { $0.filter(\.isLetter) }
                let joined = core.joined().lowercased()
                // At least one piece must be a non-word, otherwise this is just two real words ("in to").
                // Only short fragments are rejoined: whole words ("chlorophyll absorbs light") are never glued together.
                guard (4...14).contains(joined.count), core.contains(where: { $0.count <= 4 }), core.allSatisfy({ $0.count <= 9 }),
                      lexicon.known(joined), core.contains(where: { !lexicon.known($0.lowercased()) || $0.count <= 2 }) else { continue }
                let trailing = String(parts.last!.reversed().prefix(while: { !$0.isLetter }).reversed())
                merged.append(core.joined() + trailing)
                i += span
                done = true
                break
            }
            if !done { merged.append(tokens[i]); i += 1 }
        }
        tokens = merged

        // 2. Split run-together words: "foodusing" -> "food using"; 3. snap near-misses to known spellings.
        let result: [String] = tokens.flatMap { token -> [String] in
            let core = token.filter(\.isLetter)
            guard core.count >= 5, core.count == token.filter({ !".,;:!?()\"'".contains($0) }).count,
                  core != core.uppercased() else { return [token] }
            let lower = core.lowercased()
            if lexicon.known(lower) { return [token] }
            let prefix = String(token.prefix(while: { !$0.isLetter })), suffix = String(token.reversed().prefix(while: { !$0.isLetter }).reversed())
            let chars = Array(lower)
            if core.count >= 6 {
                var best: (first: String, second: String)?
                for cut in 3...(core.count - 3) {
                    let a = String(chars[..<cut]), b = String(chars[cut...])
                    if lexicon.known(a), lexicon.known(b), best == nil || abs(a.count - b.count) < abs(best!.first.count - best!.second.count) { best = (a, b) }
                }
                if let best { return [prefix + match(case: core, best.first), match(case: "x", best.second) + suffix] }
            }
            let tolerance = core.count >= 9 ? 2 : 1
            let close = anchors.filter { abs($0.count - lower.count) <= tolerance && editDistance(lower, $0) <= tolerance }
            var fix: String?
            if close.count == 1 { fix = close[0] }
            else if close.isEmpty {
                let nearby = lexicon.guesses(lower).filter { $0.allSatisfy(\.isLetter) && editDistance(lower, $0.lowercased()) <= tolerance }
                if nearby.count == 1 { fix = nearby[0].lowercased() }
            }
            guard let fix else { return [token] }
            return [prefix + match(case: core, fix) + suffix]
        }
        return result.joined(separator: " ")
    }

    private static func match(case reference: String, _ word: String) -> String {
        reference.first?.isUppercase == true ? word.prefix(1).uppercased() + word.dropFirst() : word
    }

    static func editDistance(_ first: String, _ second: String) -> Int {
        let a = Array(first), b = Array(second)
        if a.isEmpty { return b.count }
        var previous = Array(0...b.count)
        for (i, left) in a.enumerated() {
            var row = [i + 1]
            for (j, right) in b.enumerated() { row.append(min(previous[j + 1] + 1, row[j] + 1, previous[j] + (left == right ? 0 : 1))) }
            previous = row
        }
        return previous.last ?? 0
    }

    // MARK: On-device model

    /// A model line is accepted only when every word of it is a small, local correction of what OCR read:
    /// each group of original words maps to a group of new words within a few letter edits, and any merge or split
    /// must produce real dictionary words. A garbled line therefore stays garbled instead of becoming fluent fiction.
    static func acceptable(original: String, corrected: String) -> Bool {
        let a = original.trimmingCharacters(in: .whitespaces), b = corrected.trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty else { return false }
        if a == b { return true }
        guard a.filter(\.isNumber) == b.filter(\.isNumber) else { return false }
        let old = a.split(separator: " ").map(String.init), new = b.split(separator: " ").map(String.init)
        guard !old.isEmpty, !new.isEmpty else { return false }
        let lexicon = Lexicon(vocabulary: [])
        func letters(_ tokens: ArraySlice<String>) -> String { tokens.joined().lowercased().filter(\.isLetter) }
        func known(_ tokens: ArraySlice<String>) -> Bool { tokens.allSatisfy { lexicon.known($0.lowercased().filter(\.isLetter)) } }
        // reachable[i][j]: old[..<i] can be explained by new[..<j].
        var reachable = Array(repeating: Array(repeating: false, count: new.count + 1), count: old.count + 1)
        reachable[0][0] = true
        for i in 0...old.count {
            for j in 0...new.count where reachable[i][j] {
                for (x, y) in [(1, 1), (2, 1), (3, 1), (1, 2), (1, 3), (2, 2)] where i + x <= old.count && j + y <= new.count {
                    let before = old[i..<(i + x)], after = new[j..<(j + y)]
                    let p = letters(before), q = letters(after)
                    if p.isEmpty || q.isEmpty {
                        // Numbers and punctuation must be unchanged.
                        if x == 1, y == 1, before.first == after.first { reachable[i + x][j + y] = true }
                        continue
                    }
                    if (x != y || x > 1), !(y == 1 ? known(after) : known(after)) { continue }
                    if x == y, x == 1, p == q { reachable[i + x][j + y] = true; continue }
                    let limit = max(1, Int(0.34 * Double(max(p.count, q.count))))
                    if editDistance(p, q) <= limit { reachable[i + x][j + y] = true }
                }
            }
        }
        return reachable[old.count][new.count]
    }

    private static func refineWithModel(_ text: String, vocabulary: [String]) async -> String? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable else { return nil }
        let lines = text.components(separatedBy: "\n")
        let indexes = lines.indices.filter { lines[$0].contains(where: \.isLetter) }
        guard !indexes.isEmpty else { return nil }
        var output = lines
        var changed = false
        var batch: [Int] = []
        var size = 0
        func flushBatch() async {
            guard !batch.isEmpty else { return }
            defer { batch = []; size = 0 }
            let numbered = batch.map { "\($0 + 1)| \(lines[$0])" }.joined(separator: "\n")
            let hint = vocabulary.isEmpty ? "" : "\nSubject words that may appear: \(vocabulary.prefix(12).joined(separator: ", "))."
            let instructions = """
            You correct text recognition (OCR) errors in a student's handwritten notes.
            Rules:
            1. Fix only reading mistakes: misread letters, words split into pieces, words run together.
            2. Never add, remove, reorder, explain or summarise anything. Never add facts.
            3. If a line is unclear, return it unchanged.
            4. Return exactly one output line per input line, keeping the same "number| " prefix.
            """
            let session = LanguageModelSession(instructions: instructions)
            let prompt = "Correct these lines.\(hint)\n\n\(numbered)"
            guard let response = try? await session.respond(to: prompt) else { return }
            for raw in response.content.components(separatedBy: "\n") {
                guard let bar = raw.firstIndex(of: "|"), let number = Int(raw[..<bar].trimmingCharacters(in: .whitespaces)),
                      batch.contains(number - 1) else { continue }
                let corrected = String(raw[raw.index(after: bar)...]).trimmingCharacters(in: .whitespaces)
                if acceptable(original: lines[number - 1], corrected: corrected), corrected != lines[number - 1] {
                    output[number - 1] = corrected
                    changed = true
                }
            }
        }
        for index in indexes {
            batch.append(index)
            size += lines[index].count
            if batch.count >= 24 || size >= 2200 { await flushBatch() }
        }
        await flushBatch()
        return changed ? output.joined(separator: "\n") : nil
        #else
        return nil
        #endif
    }
}
