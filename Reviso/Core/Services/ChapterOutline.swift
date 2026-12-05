import Foundation

/// Uses a chapter's own overview list to recover broad sections in flattened scans.
enum ChapterOutline {
    static func anchors(in document: MindMapUnderstoodDocument) -> [String] {
        let central = MindMapDocumentUnderstanding.tokens(document.centralTitle)
        for section in document.sections {
            for paragraph in section.paragraphs {
                guard let regex = try? NSRegularExpression(pattern: #"(?:^|[.!?]\s+)([^.!?]{3,180}?)\s+are\s+examples\s+of\s+([^.!?]+)"#, options: .caseInsensitive),
                      let match = regex.firstMatch(in: paragraph, range: NSRange(paragraph.startIndex..<paragraph.endIndex, in: paragraph)),
                      let list = Range(match.range(at: 1), in: paragraph), let category = Range(match.range(at: 2), in: paragraph),
                      !central.intersection(MindMapDocumentUnderstanding.tokens(String(paragraph[category]))).isEmpty else { continue }
                let labels = String(paragraph[list]).replacingOccurrences(of: #"\s+(?:and|or)\s+"#, with: ",", options: [.regularExpression, .caseInsensitive])
                    .split(separator: ",").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                guard (3...7).contains(labels.count), labels.allSatisfy({ $0.split(whereSeparator: \.isWhitespace).count <= 3 && $0.count > 3 }) else { continue }
                return DocumentTopicExtractor.uniqueTopics(labels).map { $0.prefix(1).uppercased() + $0.dropFirst() }
            }
        }
        return []
    }

    static func assignments(in document: MindMapUnderstoodDocument, anchors: [String]) -> [String: String] {
        var result: [String: String] = [:]
        var current: String?
        func matches(_ text: String, _ anchor: String) -> Bool {
            let terms = MindMapDocumentUnderstanding.tokens(text)
            return MindMapDocumentUnderstanding.tokens(anchor).allSatisfy { target in
                terms.contains { word in word == target || (min(word.count, target.count) >= 6 && word.prefix(6) == target.prefix(6)) }
            }
        }
        for section in document.sections {
            if sameTitle(section.title, document.centralTitle) { continue }
            let headingMatches = anchors.filter { matches(section.title, $0) }
            let bodyMatches = anchors.filter { matches(section.paragraphs.joined(separator: " "), $0) }
            if headingMatches.count == 1 { current = headingMatches[0] }
            else if headingMatches.isEmpty, bodyMatches.count == 1,
                    section.title.split(whereSeparator: \.isWhitespace).count == 1, section.title.count >= 10,
                    section.title != section.title.uppercased() { current = bodyMatches[0] }
            if let current { result[section.id] = current }
        }
        return result
    }

    static func sameTitle(_ first: String, _ second: String) -> Bool {
        let a = MindMapDocumentUnderstanding.key(first), b = MindMapDocumentUnderstanding.key(second)
        if a == b { return true }
        // A scan may repeat its title with one misread letter, e.g. Life / Like.
        guard a.count >= 9, abs(a.count - b.count) <= 1 else { return false }
        var row = Array(0...b.count)
        let right = Array(b)
        for (index, left) in a.enumerated() {
            var next = [index + 1]
            for (j, item) in right.enumerated() { next.append(min(row[j + 1] + 1, next[j] + 1, row[j] + (left == item ? 0 : 1))) }
            row = next
        }
        return row.last == 1
    }

    static func title(_ text: String) -> String {
        text.replacingOccurrences(of: #"^(?:(?:\d+|[IVX]+)[.)]?\s+)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!)-\"'"))
    }

    static func isBroadSection(_ section: MindMapSourceSection, anchor: String) -> Bool {
        guard section.title.split(whereSeparator: \.isWhitespace).count == 1, section.title.count >= 10 else { return false }
        let body = MindMapDocumentUnderstanding.tokens(section.paragraphs.joined(separator: " "))
        return MindMapDocumentUnderstanding.tokens(anchor).allSatisfy { term in
            body.contains { $0 == term || (min($0.count, term.count) >= 6 && $0.prefix(6) == term.prefix(6)) }
        }
    }
}
