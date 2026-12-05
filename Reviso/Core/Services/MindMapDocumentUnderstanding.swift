import Foundation

struct MindMapSourceSection: Sendable {
    var id: String
    var title: String
    var level: Int
    var page: Int?
    var parentID: String?
    var paragraphs: [String]

    var text: String { ([title] + paragraphs).joined(separator: "\n") }
    var reference: MindMapSource {
        MindMapSource(page: page, section: title, excerpt: paragraphs.joined(separator: "\n\n"))
    }
}

struct MindMapUnderstoodDocument: Sendable {
    var centralTitle: String
    var sections: [MindMapSourceSection]
    var warnings: [String]
}

enum MindMapDocumentUnderstanding {
    static func read(_ text: String, title: String, chapterTitle: String) -> MindMapUnderstoodDocument {
        let text = StudyTextNormalizer.clean(text)
        var sections: [MindMapSourceSection] = []
        var stack: [(level: Int, id: String)] = []
        var page: Int?
        var paragraph: [String] = []
        var current: Int?
        func flush() {
            guard !paragraph.isEmpty else { return }
            let value = paragraph.joined(separator: " ")
            if let index = current {
                sections[index].paragraphs.append(value)
            } else {
                sections.append(MindMapSourceSection(id: "s\(sections.count)", title: "Source notes", level: 0,
                                                    page: page, parentID: nil, paragraphs: [value]))
                current = sections.count - 1
            }
            paragraph = []
        }
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let pageNumber = pageNumber(in: line) {
                flush()
                page = pageNumber
                // A page boundary is a source boundary, even in a continuing section.
                if let index = current, !sections[index].paragraphs.isEmpty {
                    let previous = sections[index]
                    sections.append(MindMapSourceSection(id: "s\(sections.count)", title: previous.title, level: previous.level,
                                                         page: page, parentID: previous.parentID, paragraphs: []))
                    current = sections.count - 1
                }
                continue
            }
            if line.isEmpty { flush(); continue }
            let inline = inlineHeading(in: line)
            if let heading = inline.map({ (title: $0.title, level: 2) }) ?? heading(in: line) {
                flush()
                while let last = stack.last, last.level >= heading.level { stack.removeLast() }
                let id = "s\(sections.count)"
                sections.append(MindMapSourceSection(id: id, title: heading.title, level: heading.level, page: page,
                                                    parentID: stack.last?.id, paragraphs: []))
                stack.append((heading.level, id))
                current = sections.count - 1
                if let inline, !inline.body.isEmpty { paragraph.append(inline.body) }
            } else if line.range(of: #"^[-•*]\s+"#, options: .regularExpression) != nil {
                flush()
                paragraph.append(StudyTextNormalizer.sentence(line))
            } else if line.contains("\t") || isFormula(line) {
                flush()
                paragraph.append(line)
                flush()
            } else {
                paragraph.append(line)
            }
        }
        flush()
        let headings = sections.filter { $0.level > 0 && !isSupportingHeading($0.title) }
        let chapterKey = key(chapterTitle)
        let first = headings.first
        let topHeadings = headings.filter { $0.parentID == nil }
        let fileTitle = URL(fileURLWithPath: title).deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: #"\s+[—–-]\s+(?:notes|scan|photos|syllabus).*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        let descriptiveFileTitle = !fileTitle.isEmpty && fileTitle.split(whereSeparator: \.isWhitespace).count <= 8
            && !["document", "notes", "scan", "source"].contains(key(fileTitle))
        let central: String
        // A document-wide title takes precedence over the chapter currently open in Library.
        if let first, first.level == 1, topHeadings.count == 1,
           headings.dropFirst().contains(where: { $0.parentID == first.id }) {
            central = first.title
        } else if topHeadings.count > 1, topHeadings.contains(where: { $0.level == 1 }), descriptiveFileTitle {
            central = fileTitle
        } else if let exact = headings.first(where: { key($0.title) == chapterKey }) {
            central = exact.title
        } else {
            if descriptiveFileTitle {
                central = fileTitle
            } else if DocumentTopicExtractor.isGrounded(chapterTitle, in: text) {
                central = chapterTitle
            } else {
                central = first?.title ?? "Study concepts"
            }
        }
        var warnings: [String] = []
        if headings.isEmpty { warnings.append("The source has no consistent headings. Concept groupings are inferred from its paragraphs; check the source notes when revising.") }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 80 {
            warnings.append("The source contains little readable text. The map may need more notes or a clearer scan.")
        }
        return MindMapUnderstoodDocument(centralTitle: central, sections: sections, warnings: warnings)
    }

    static func key(_ title: String) -> String {
        title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func tokens(_ text: String) -> Set<String> {
        let stop: Set<String> = ["the", "and", "for", "with", "from", "that", "this", "are", "has", "into", "its", "their", "these", "which", "through", "chapter", "topic", "notes", "source", "study", "process", "processes"]
        return Set(key(text).split(separator: " ").map(String.init).filter { $0.count > 2 && !stop.contains($0) })
    }

    static func isSupportingHeading(_ title: String) -> Bool {
        let key = key(title)
        return ["summary", "key points", "important points", "examples", "example", "definition", "definitions", "formula", "formulas", "equations", "exercise", "exercises", "contents", "table of contents", "references", "page", "activity", "activities", "questions", "answer", "answers", "source notes"].contains(key)
            || key.hasPrefix("example ") || key.hasPrefix("activity ") || key.hasPrefix("figure ")
    }

    static func isFormula(_ line: String) -> Bool {
        line.contains("=") || line.contains("→") || line.contains("⇌") || line.contains("∝")
    }

    private static func pageNumber(in line: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"^\[\[Page (\d+)\]\]$"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..<line.endIndex, in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return Int(line[range])
    }

    private static func heading(in line: String) -> (title: String, level: Int)? {
        guard !isFormula(line), !line.contains("\t"), !line.hasPrefix("[["),
              !line.allSatisfy({ $0.isNumber || $0.isWhitespace }) else { return nil }
        let hashes = line.prefix(while: { $0 == "#" }).count
        if hashes > 0 {
            let title = line.dropFirst(hashes).trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty ? nil : (title, min(6, hashes))
        }
        let numbered = line.range(of: #"^\d+(?:\.\d+)*[.)]?\s+"#, options: .regularExpression)
        let title = (numbered.map { String(line[$0.upperBound...]) } ?? line.trimmingCharacters(in: CharacterSet(charactersIn: "*: ")))
            .trimmingCharacters(in: CharacterSet(charactersIn: ". !)-"))
        guard title.count <= 100, title.split(whereSeparator: \.isWhitespace).count <= 10,
              !title.hasSuffix("?"), !title.hasSuffix("!"),
              title.contains(where: \.isLetter) else { return nil }
        let titleKey = key(title)
        if ["camscanner", "adobe scan", "microsoft lens", "ncert", "cbse"].contains(titleKey)
            || ["fig ", "figure ", "table ", "page ", "scanned by ", "scanned with "].contains(where: { titleKey.hasPrefix($0) }) {
            return nil
        }
        if line.hasPrefix("-") || line.hasPrefix("•") { return nil }
        if line.hasSuffix("."), title.split(whereSeparator: \.isWhitespace).count > 5 { return nil }
        if title.range(of: #"\b(?:is|are|has|have|uses|contains|occurs|helps|carries|binds|released|from|through)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        if let numbered {
            let prefix = line[numbered].trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ".)"))
            return (title, min(6, prefix.split(separator: ".").count + 1))
        }
        let words = title.split(whereSeparator: \.isWhitespace)
        let capitals = words.filter { $0.first?.isUppercase == true }.count
        guard line.hasSuffix(":") || line.hasPrefix("**") || capitals * 2 >= words.count else { return nil }
        return (title, title == title.uppercased() && words.count > 1 ? 1 : 2)
    }

    private static func inlineHeading(in line: String) -> (title: String, body: String)? {
        guard !line.hasPrefix("#"), !line.hasPrefix("[[") else { return nil }
        let separator = line.firstIndex(of: ":").map { $0..<(line.index(after: $0)) }
            ?? line.range(of: #"\.\s*[-–]\s+"#, options: .regularExpression)
        guard let separator else { return nil }
        let title = ChapterOutline.title(StudyTextNormalizer.sentence(String(line[..<separator.lowerBound])))
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"'.–-"))
        let words = title.split(whereSeparator: \.isWhitespace)
        let titleKey = key(title)
        guard !words.isEmpty, words.count <= 8, title.count <= 80,
              !["like", "note", "notes", "tip", "hint", "remember", "important", "eg", "e g", "for example",
                "aim", "observation", "conclusion", "materials required", "ans", "answer", "question"].contains(titleKey),
              !["step ", "fig ", "figure ", "table ", "q "].contains(where: { titleKey.hasPrefix($0) }),
              titleKey.range(of: #"^(?:q|ans)\d+$"#, options: .regularExpression) == nil,
              title.range(of: #"\b(?:is|are|has|have|which|that|because|since)\b"#, options: [.regularExpression, .caseInsensitive]) == nil,
              title.contains(where: \.isLetter) else { return nil }
        let body = line[separator.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " -–\"'"))
        return (title, body)
    }
}
