import Foundation

/// Source understanding → scored concepts → semantic grouping → balanced tree → validation.
/// The full list of upload tags is deliberately independent of visible map branches.
enum IntelligentMindMapService {
    private struct Concept {
        var id: String
        var title: String
        var parent: String?
        var sections: [MindMapSourceSection]
        var score: Double
        var rationale: String
        var inferred: Bool = false
        var text: String { sections.map(\.text).joined(separator: "\n") }
    }

    static func generate(for chapter: ChapterItem, sourceTitle: String, text: String) async throws -> (map: MindMapDocument, engine: String) {
        let text = try UploadedStudyContent.requireText(text)
        let document = MindMapDocumentUnderstanding.read(text, title: sourceTitle, chapterTitle: chapter.title)
        let local = build(document: document)
        var root = local.root
        var warnings = document.warnings + local.warnings
        let engine = "Uploaded material"
        let validated = validate(root, source: document)
        root = validated.root
        warnings += validated.warnings
        var map = MindMapDocument(id: UUID(), chapterID: chapter.id, title: "\(root.title) · Concept Map",
                                  sourceDocumentName: sourceTitle, rootConcept: root.title, branches: [], createdAt: Date())
        map.replaceRoot(root)
        map.generationVersion = 2
        map.generationNotes = Array(Set(warnings)).sorted()
        return (map, engine)
    }

    /// Creates a compact, source-linked hierarchy without supplying any outside facts.
    static func localMap(for chapter: ChapterItem, sourceTitle: String, text: String) throws -> MindMapDocument {
        let text = try UploadedStudyContent.requireText(text)
        let document = MindMapDocumentUnderstanding.read(text, title: sourceTitle, chapterTitle: chapter.title)
        let result = build(document: document)
        let validated = validate(result.root, source: document)
        var map = MindMapDocument(id: UUID(), chapterID: chapter.id, title: "\(document.centralTitle) · Concept Map",
                                  sourceDocumentName: sourceTitle, rootConcept: document.centralTitle, branches: [], createdAt: Date())
        map.replaceRoot(validated.root)
        map.generationVersion = 2
        map.generationNotes = document.warnings + result.warnings + validated.warnings
        return map
    }

    private static func build(document: MindMapUnderstoodDocument) -> (root: MindMapNode, warnings: [String]) {
        let centralKey = canonical(document.centralTitle)
        var concepts: [Concept] = []
        var sectionToConcept: [String: String] = [:]
        var byKey: [String: Int] = [:]
        let hasHeadings = document.sections.contains { $0.level > 0 }
        let anchors = ChapterOutline.anchors(in: document)
        let assignments = ChapterOutline.assignments(in: document, anchors: anchors)
        for anchor in anchors {
            byKey[canonical(anchor)] = concepts.count
            concepts.append(Concept(id: "c\(concepts.count)", title: anchor, parent: nil, sections: [], score: 1,
                rationale: "A major process named in the chapter overview."))
        }
        for section in document.sections {
            let titles: [String]
            if section.level > 0, !MindMapDocumentUnderstanding.isSupportingHeading(section.title) {
                titles = [section.title]
            } else if !hasHeadings || section.title == "Source notes" {
                titles = DocumentTopicExtractor.chunks(from: section.paragraphs.joined(separator: "\n"))
                    .flatMap { DocumentTopicExtractor.topics(in: $0) }.compactMap(cleanConceptTitle)
            } else { titles = [] }
            for rawTitle in titles {
                var title = ChapterOutline.title(rawTitle)
                if let anchor = assignments[section.id], ChapterOutline.isBroadSection(section, anchor: anchor) { title = anchor }
                let key = canonical(title)
                let hasChildren = document.sections.contains { $0.parentID == section.id }
                guard !key.isEmpty, key != centralKey, !ChapterOutline.sameTitle(title, document.centralTitle), title.count <= 100,
                      !section.paragraphs.isEmpty || hasChildren,
                      !MindMapDocumentUnderstanding.isSupportingHeading(title),
                      !MindMapDocumentUnderstanding.isFormula(title) else { continue }
                var evidence = section
                if section.level == 0 {
                    // Evidence is the sentences that mention the concept, not the whole paragraph, so each node's
                    // details describe that concept instead of repeating the same block everywhere.
                    let matching = splitSentences(section.paragraphs).filter { DocumentTopicExtractor.isGrounded(title, in: $0) }
                    if !matching.isEmpty { evidence.paragraphs = definingSentencesFirst(matching, title: title) }
                }
                if let existing = byKey[key] {
                    if !concepts[existing].sections.contains(where: { $0.id == section.id }) { concepts[existing].sections.append(evidence) }
                    sectionToConcept[section.id] = concepts[existing].id
                } else {
                    let id = "c\(concepts.count)"
                    byKey[key] = concepts.count
                    let definition = section.text.range(of: #"\b(?:is|are|means|refers to|defined as)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
                    // Structure, explanatory value and relevance matter more than repeated headings.
                    let score = 0.35 + (section.level > 0 ? 0.2 : 0) + (definition ? 0.12 : 0)
                        + (title.split(whereSeparator: \.isWhitespace).count <= 5 ? 0.08 : 0)
                        + (!section.paragraphs.isEmpty ? 0.12 : 0)
                    let anchorParent = assignments[section.id].flatMap { byKey[canonical($0)] }.map { concepts[$0].id }
                    concepts.append(Concept(id: id, title: title, parent: anchorParent, sections: [evidence], score: score,
                                            rationale: section.level > 0 ? "Concept identified in a source heading." : "Concept identified in a source explanation."))
                    sectionToConcept[section.id] = id
                }
            }
        }
        // Terms the source defines or describes inside a headed section become child concepts of that section.
        if hasHeadings {
            for section in document.sections where section.level > 0 && !MindMapDocumentUnderstanding.isSupportingHeading(section.title) {
                guard let parentID = sectionToConcept[section.id] else { continue }
                for term in definedTerms(in: section.paragraphs).prefix(5) {
                    let key = canonical(term.term)
                    guard byKey[key] == nil, key != centralKey, !ChapterOutline.sameTitle(term.term, section.title),
                          !ChapterOutline.sameTitle(term.term, document.centralTitle) else { continue }
                    var evidence = section
                    evidence.paragraphs = [term.sentence]
                    byKey[key] = concepts.count
                    concepts.append(Concept(id: "c\(concepts.count)", title: term.term, parent: parentID, sections: [evidence],
                                            score: term.definitional ? 0.5 : 0.4,
                                            rationale: "Described in the \(section.title) section of the source."))
                }
            }
        }
        // Supporting headings (examples, equations, exercises) enrich their actual parent.
        let sectionLookup = Dictionary(uniqueKeysWithValues: document.sections.map { ($0.id, $0) })
        for section in document.sections where MindMapDocumentUnderstanding.isSupportingHeading(section.title) {
            let terms = MindMapDocumentUnderstanding.tokens(section.paragraphs.joined(separator: " "))
            let bestMatch = concepts.enumerated().filter { _, concept in
                concept.sections.contains { $0.parentID == section.parentID || $0.id == section.parentID }
            }.map { index, concept in
                (index, overlap(MindMapDocumentUnderstanding.tokens(concept.title), terms))
            }.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
            let structuralParent = section.parentID.flatMap { sectionToConcept[$0] }
                .flatMap { id in concepts.firstIndex(where: { $0.id == id }) }
            if let index = bestMatch ?? structuralParent {
                concepts[index].sections.append(section)
            }
        }
        for index in concepts.indices {
            if anchors.contains(concepts[index].title) { continue }
            if let sectionParent = concepts[index].sections.first?.parentID,
               let conceptParent = sectionToConcept[sectionParent], conceptParent != concepts[index].id {
                concepts[index].parent = conceptParent
                concepts[index].rationale = "The source nests this concept under \(sectionLookup[sectionParent]?.title ?? "its parent")."
            }
        }
        // Semantic grouping considers concept phrases and their explanatory context, across sections.
        let original = concepts
        for index in concepts.indices {
            let child = concepts[index]
            if anchors.contains(child.title) { continue }
            let threshold = child.parent == nil ? 0.7 : 0.95
            let ranked = original.filter { $0.id != child.id && $0.id != child.parent }.map { parent in
                (parent, relationshipScore(child: child, parent: parent))
            }.filter { $0.1 >= threshold }.sorted {
                if $0.1 == $1.1 { return $0.0.id < $1.0.id }
                return $0.1 > $1.1
            }
            if let (parent, _) = ranked.first,
               !wouldCycle(child: child.id, parent: parent.id, concepts: concepts) {
                concepts[index].parent = parent.id
                concepts[index].inferred = true
                let evidence = relationshipEvidence(child: child, parent: parent) ?? ""
                concepts[index].rationale = "Grouped with \(parent.title) using source context.\(evidence.isEmpty ? "" : " Evidence: \(evidence)")"
            }
            let relevance = overlap(MindMapDocumentUnderstanding.tokens(child.text), MindMapDocumentUnderstanding.tokens(document.centralTitle))
            let connections = original.filter { relationshipScore(child: $0, parent: child) >= 0.7 }.count
            concepts[index].score = min(1, child.score + relevance * 0.1 + min(0.12, Double(connections) * 0.03))
        }

        var root = MindMapNode(title: document.centralTitle, kind: .central, importance: 1)
        let centralSections = document.sections.filter { canonical($0.title) == centralKey || $0.title == "Source notes" }
        enrich(&root, sections: centralSections)
        let rootCandidates = concepts.filter { $0.parent == nil }.sorted { $0.score == $1.score ? conceptOrder($0.id) < conceptOrder($1.id) : $0.score > $1.score }
        // Budget applies to visual concepts, while omitted explanations stay in source-linked details.
        let majorLimit = min(7, rootCandidates.count)
        let majorIDs = Set(rootCandidates.prefix(majorLimit).map(\.id))
        // Allocate the visual budget across levels, so a detailed early chapter cannot consume the map.
        var visibleIDs = majorIDs
        var depths = Dictionary(uniqueKeysWithValues: majorIDs.map { ($0, 1) })
        for depth in 2...4 {
            let eligible = concepts.filter { $0.parent.flatMap { depths[$0] } == depth - 1 }
                .sorted { $0.score == $1.score ? conceptOrder($0.id) < conceptOrder($1.id) : $0.score > $1.score }
            var childCounts: [String: Int] = [:]
            for concept in eligible {
                guard let parent = concept.parent else { continue }
                let limit = 5
                guard visibleIDs.count < 43, childCounts[parent, default: 0] < limit else { continue }
                visibleIDs.insert(concept.id)
                depths[concept.id] = depth
                childCounts[parent, default: 0] += 1
            }
        }
        var retained = Set<String>()
        func makeNode(_ concept: Concept, depth: Int) -> MindMapNode {
            retained.insert(concept.id)
            var node = MindMapNode(title: concept.title, kind: depth == 1 ? .major : (depth > 2 ? .subconcept : .concept),
                                   importance: concept.score, confidence: concept.inferred ? 0.75 : 1,
                                   groupingRationale: concept.rationale)
            enrich(&node, sections: concept.sections)
            let children = concepts.filter { $0.parent == concept.id }.sorted { $0.score == $1.score ? conceptOrder($0.id) < conceptOrder($1.id) : $0.score > $1.score }
            let visible = children.filter { visibleIDs.contains($0.id) }
            node.children = visible.map { makeNode($0, depth: depth + 1) }
            for child in children where !visible.contains(where: { $0.id == child.id }) {
                attachSupporting(child, to: &node, concepts: concepts, visited: [])
            }
            return node
        }
        // Keep the source's reading order after importance-based selection.
        root.children = concepts.filter { majorIDs.contains($0.id) }.map { makeNode($0, depth: 1) }
        for concept in rootCandidates where !majorIDs.contains(concept.id) {
            attachSupporting(concept, to: &root, concepts: concepts, visited: [])
        }
        diversifySummaries(&root)
        addCrossLinks(to: &root, document: document)
        // Retain sections that cannot safely be assigned rather than inventing a relationship.
        let assignedSectionIDs = Set(concepts.flatMap { $0.sections.map(\.id) } + centralSections.map(\.id))
        let unassigned = document.sections.filter { !assignedSectionIDs.contains($0.id) }
        enrich(&root, sections: unassigned)
        if root.summary.isEmpty { root.summary = "A concept overview of \(document.centralTitle). Select a concept for its source explanation." }
        var warnings: [String] = []
        if concepts.count > retained.count {
            warnings.append("\(concepts.count - retained.count) supporting concepts are kept in node details to keep the overview readable. Source notes retain the full document.")
        }
        if concepts.contains(where: \.inferred) { warnings.append("Some relationships are inferred from source terminology. Their details show the grouping rationale and source references.") }
        if concepts.isEmpty { warnings.append("No reliable concept hierarchy could be identified. Read the source notes or add clearer headings before regenerating.") }
        return (root, warnings)
    }

    // MARK: Concept title quality, in-section terms, sentence evidence and cross-links

    private static let genericSingleWords: Set<String> = [
        "food", "energy", "water", "body", "plants", "animals", "organisms", "humans", "parts", "types", "ways",
        "things", "materials", "substances", "process", "example", "examples", "functions", "result", "results", "equation", "formula"
    ]
    private static let trailingFunctionWords: Set<String> = [
        "and", "or", "of", "in", "to", "the", "a", "an", "with", "by", "for", "from", "on", "at", "as", "is", "are"
    ]
    private static let predicateVerbs =
        #"\b(?:needs?|requires?|produces?|carr(?:y|ies)|takes?|occurs?|releases?|absorbs?|pumps?|filters?|uses?|forms?|allows?|contains?|helps?|makes?|converts?|transports?|removes?|stores?|prepares?|enters?|exchanges?|depends?|involves?)\b"#
    private static let pronounsAndFillers: Set<String> = [
        "it", "they", "this", "these", "those", "there", "we", "you", "which", "what", "some", "many", "all", "each", "one",
        "other", "another", "such", "both", "most", "any", "he", "she", "i", "that", "here", "then", "also", "however"
    ]

    /// Turns a phrase pulled from running text into a usable label, or nil if it is not one
    /// ("Aerobic respiration needs oxygen and" -> "Aerobic respiration"; "food" -> nil).
    static func cleanConceptTitle(_ raw: String) -> String? {
        var title = ChapterOutline.title(raw)
        if let verb = title.range(of: predicateVerbs, options: [.regularExpression, .caseInsensitive]), verb.lowerBound > title.startIndex {
            title = String(title[..<verb.lowerBound])
        }
        var words = title.split(whereSeparator: \.isWhitespace).map(String.init)
        while let last = words.last, trailingFunctionWords.contains(last.lowercased()) { words.removeLast() }
        while words.count > 1, let first = words.first, ["the", "a", "an"].contains(first.lowercased()) { words.removeFirst() }
        guard !words.isEmpty else { return nil }
        if words.count == 1, genericSingleWords.contains(words[0].lowercased()) { return nil }
        return words.joined(separator: " ")
    }

    /// Sentence and clause split that keeps every piece an exact substring of the source paragraph.
    static func splitSentences(_ paragraphs: [String]) -> [String] {
        paragraphs.flatMap { paragraph -> [String] in
            let marked = paragraph
                .replacingOccurrences(of: #"(?<=[.!?])\s+(?=[A-Z0-9])"#, with: "\u{1}", options: .regularExpression)
            return marked.components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
    }

    static func definingSentencesFirst(_ sentences: [String], title: String) -> [String] {
        func defines(_ sentence: String) -> Bool {
            sentence.range(of: #"\b(?:is|are|means|refers to|defined as)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
                && DocumentTopicExtractor.isGrounded(title, in: String(sentence.prefix(max(title.count + 12, 40))))
        }
        return sentences.filter(defines) + sentences.filter { !defines($0) }
    }

    /// Subject terms of sentences such as "Arteries carry blood away from the heart" or "Stomata are tiny pores".
    static func definedTerms(in paragraphs: [String]) -> [(term: String, sentence: String, definitional: Bool)] {
        let verbs = #"(?:is|are|occurs?|carr(?:y|ies)|pumps?|filters?|absorbs?|produces?|transports?|releases?|contains?|converts?|removes?|stores?|helps?|allows?|forms?|takes place|binds?)"#
        guard let regex = try? NSRegularExpression(
            pattern: #"^([\p{L}][\p{L}'\-]*(?:\s+[\p{L}][\p{L}'\-]*){0,2}?)\s+"# + verbs + #"\b"#, options: [.caseInsensitive]) else { return [] }
        var found: [(term: String, sentence: String, definitional: Bool)] = []
        var seen = Set<String>()
        for sentence in splitSentences(paragraphs) {
            // Clauses joined by "while", "whereas" or ";" each describe their own term.
            let clauses = sentence.replacingOccurrences(of: #"\s*;\s*|\s+\b(?:while|whereas)\b\s+"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
                .components(separatedBy: "\u{1}")
            for clause in clauses {
                var text = clause.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !MindMapDocumentUnderstanding.isFormula(text) else { continue }
                text = text.replacingOccurrences(of: #"^(?:In|On|For|During|At)\s+\p{L}+\s*,?\s+"#, with: "", options: .regularExpression)
                text = text.replacingOccurrences(of: #"^(?:The|A|An)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
                guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
                      let range = Range(match.range(at: 1), in: text) else { continue }
                // "Glucose from photosynthesis" names the term "Glucose"; the rest only says where it comes from.
                let rawTerm = String(text[range]).replacingOccurrences(of: #"\s+(?:from|in|on|by|with|to|for|during|through|into)\b.*$"#, with: "",
                                                                       options: [.regularExpression, .caseInsensitive])
                let termWords = rawTerm.split(whereSeparator: \.isWhitespace).map { $0.lowercased() }
                guard !termWords.contains(where: pronounsAndFillers.contains), let term = cleanConceptTitle(rawTerm), term.count >= 4,
                      term.split(whereSeparator: \.isWhitespace).count <= 3,
                      seen.insert(MindMapDocumentUnderstanding.key(term)).inserted else { continue }
                let definitional = text[range.upperBound...].trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("is")
                    || text[range.upperBound...].trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("are")
                found.append((term.prefix(1).uppercased() + term.dropFirst(), clause.trimmingCharacters(in: .whitespacesAndNewlines), definitional))
            }
        }
        // Definitions first, then source order.
        return found.enumerated().sorted {
            $0.element.definitional == $1.element.definitional ? $0.offset < $1.offset : $0.element.definitional && !$1.element.definitional
        }.map(\.element)
    }

    /// A section overview should not repeat the sentence one of its own terms already shows. Pick another sentence
    /// from the section when there is one; otherwise keep the opening sentence.
    private static func diversifySummaries(_ node: inout MindMapNode) {
        let childSummaries = Set(node.children.map(\.summary))
        if childSummaries.contains(node.summary) {
            let alternatives = splitSentences(node.notes).filter { !childSummaries.contains($0) && !MindMapDocumentUnderstanding.isFormula($0) }
            if let better = alternatives.first { node.summary = String(better.prefix(350)) }
        }
        for index in node.children.indices { diversifySummaries(&node.children[index]) }
    }

    /// Links concepts from different branches that one source sentence mentions together
    /// ("Glucose from photosynthesis is the fuel for respiration"). Shown under Connections in node details.
    private static func addCrossLinks(to root: inout MindMapNode, document: MindMapUnderstoodDocument) {
        struct Entry { var id: UUID; var key: String; var ancestors: Set<UUID> }
        var entries: [Entry] = []
        func walk(_ node: MindMapNode, ancestors: Set<UUID>) {
            if node.kind != .central, MindMapDocumentUnderstanding.key(node.title).count >= 4 {
                entries.append(Entry(id: node.id, key: MindMapDocumentUnderstanding.key(node.title), ancestors: ancestors))
            }
            for child in node.children { walk(child, ancestors: ancestors.union([node.id])) }
        }
        walk(root, ancestors: [])
        guard entries.count >= 2 else { return }
        var links: [UUID: [MindMapRelationship]] = [:]
        for sentence in splitSentences(document.sections.flatMap(\.paragraphs)) {
            let padded = " " + MindMapDocumentUnderstanding.key(sentence) + " "
            var mentioned = entries.filter { padded.contains(" " + $0.key + " ") }
            // "Aerobic respiration" mentions "Respiration" too: keep only the most specific label.
            mentioned = mentioned.filter { entry in !mentioned.contains { $0.id != entry.id && $0.key.contains(entry.key) && $0.key.count > entry.key.count } }
            guard mentioned.count >= 2, mentioned.count <= 3 else { continue }
            for (index, a) in mentioned.enumerated() {
                for b in mentioned[(index + 1)...] {
                    guard !a.ancestors.contains(b.id), !b.ancestors.contains(a.id) else { continue }
                    let evidence = sentence.trimmingCharacters(in: CharacterSet(charactersIn: ".!? "))
                    for (from, to) in [(a, b), (b, a)] where links[from.id, default: []].count < 3
                        && !links[from.id, default: []].contains(where: { $0.targetID == to.id }) {
                        links[from.id, default: []].append(MindMapRelationship(targetID: to.id, label: "Linked in the source", evidence: evidence))
                    }
                }
            }
        }
        for (id, relationships) in links { root.update(id: id) { $0.relationships += relationships } }
    }

    private static func enrich(_ node: inout MindMapNode, sections: [MindMapSourceSection]) {
        for section in sections {
            if !node.sources.contains(section.reference) { node.sources.append(section.reference) }
            for paragraph in section.paragraphs {
                let sentences = paragraph.components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if MindMapDocumentUnderstanding.isFormula(paragraph) { node.formulas.append(paragraph) }
                if MindMapDocumentUnderstanding.key(section.title).contains("example") || paragraph.range(of: #"\b(?:for example|such as|e\.g\.)"#, options: [.regularExpression, .caseInsensitive]) != nil {
                    node.examples.append(paragraph)
                }
                for sentence in sentences {
                    if sentence.range(of: #"\b(?:is|are|means|refers to|defined as)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
                        node.definitions.append(sentence)
                    }
                }
                node.notes.append(paragraph)
            }
        }
        node.notes = unique(node.notes)
        node.formulas = unique(node.formulas)
        node.examples = unique(node.examples)
        node.definitions = unique(node.definitions)
        node.keyPoints = Array(unique(node.definitions + node.notes.filter { !MindMapDocumentUnderstanding.isFormula($0) }).prefix(4))
        if node.summary.isEmpty {
            // Prefer the sentence that defines this concept, then the section's opening sentence, never another term's definition.
            let ownDefinition = node.definitions.first { DocumentTopicExtractor.isGrounded(node.title, in: String($0.prefix(node.title.count + 24))) }
            let opening = node.notes.first.flatMap { splitSentences([$0]).first }
            node.summary = String((ownDefinition ?? opening ?? node.definitions.first ?? "").prefix(350))
        }
    }

    private static func attachSupporting(_ concept: Concept, to node: inout MindMapNode, concepts: [Concept], visited: Set<String>) {
        guard !visited.contains(concept.id) else { return }
        node.notes.append("\(concept.title)\n\(concept.sections.flatMap(\.paragraphs).joined(separator: "\n"))")
        enrich(&node, sections: concept.sections)
        for child in concepts where child.parent == concept.id {
            attachSupporting(child, to: &node, concepts: concepts, visited: visited.union([concept.id]))
        }
    }

    private static func canonical(_ title: String) -> String {
        let key = MindMapDocumentUnderstanding.key(title)
        return ["transportation": "transport", "formulae": "formulas" ][key] ?? key
    }

    private static func conceptOrder(_ id: String) -> Int { Int(id.dropFirst()) ?? 0 }

    private static func unique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { !$0.isEmpty && seen.insert(MindMapDocumentUnderstanding.key($0)).inserted }
    }

    private static func overlap(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return Double(a.intersection(b).count) / Double(min(a.count, b.count))
    }

    private static func relationshipScore(child: Concept, parent: Concept) -> Double {
        let childKey = canonical(child.title), parentKey = canonical(parent.title)
        guard childKey != parentKey else { return 0 }
        let childWords = MindMapDocumentUnderstanding.tokens(child.title)
        let parentWords = MindMapDocumentUnderstanding.tokens(parent.title)
        // A familiar subject association alone is not evidence that this document teaches that relationship.
        guard let evidence = relationshipEvidence(child: child, parent: parent),
              evidence.range(of: #"\b(?:(?:is|are)\s+not|not\s+(?:a|an)\s+(?:part|component|type|unit)|unrelated\s+to|independent\s+of)\b"#,
                             options: [.regularExpression, .caseInsensitive]) == nil else { return 0 }
        let childPhrase = NSRegularExpression.escapedPattern(for: child.title)
        let parentPhrase = NSRegularExpression.escapedPattern(for: parent.title)
        let explicitPatterns = [
            "\\b\(childPhrase)\\b[^.!?\\n]{0,80}\\b(?:units?|components?|parts?|types?|forms?|modes?|stages?|steps?)\\s+(?:in|of|within)\\s+(?:the\\s+)?\(parentPhrase)\\b",
            "\\b\(parentPhrase)\\b\\s+(?:includes?|contains?|comprises?)\\s+(?:the\\s+)?\(childPhrase)\\b"
        ]
        if explicitPatterns.contains(where: { (child.text + "\n" + parent.text).range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }) {
            return 0.96
        }
        if !parentWords.isEmpty, parentWords.isSubset(of: childWords), childWords.count > parentWords.count { return 0.9 }
        let context = MindMapDocumentUnderstanding.tokens(parent.text)
        let shared = overlap(childWords, context)
        // Require the complete concept phrase in its parent's explanation, not one common noun.
        if shared >= 0.8, DocumentTopicExtractor.isGrounded(child.title, in: parent.text),
           parent.sections.contains(where: { $0.level > 0 }),
           (parent.sections.first.flatMap { Int($0.id.dropFirst()) } ?? 0) < (child.sections.first.flatMap { Int($0.id.dropFirst()) } ?? 0) {
            return 0.72
        }
        return 0
    }

    private static func relationshipEvidence(child: Concept, parent: Concept) -> String? {
        let sections = child.sections + parent.sections
        for section in sections {
            for paragraph in section.paragraphs {
                let context = section.level > 0 ? section.title + "\n" + paragraph : paragraph
                if DocumentTopicExtractor.isGrounded(child.title, in: context),
                   DocumentTopicExtractor.isGrounded(parent.title, in: context) {
                    return String(paragraph.prefix(280))
                }
            }
        }
        return nil
    }

    private static func wouldCycle(child: String, parent: String, concepts: [Concept]) -> Bool {
        var cursor: String? = parent
        var visited = Set<String>()
        while let id = cursor {
            if id == child || !visited.insert(id).inserted { return true }
            cursor = concepts.first(where: { $0.id == id })?.parent
        }
        return false
    }

    static func validate(_ root: MindMapNode, source: MindMapUnderstoodDocument) -> (root: MindMapNode, warnings: [String]) {
        let sourceText = source.sections.map(\.text).joined(separator: "\n")
        let sourceReferences = Set(source.sections.map(\.reference))
        // A reference may quote just the sentence a concept came from, so accept any excerpt found inside its section.
        let sectionBodies = Dictionary(grouping: source.sections, by: { "\($0.title)|\($0.page ?? -1)" })
            .mapValues { $0.map { $0.paragraphs.joined(separator: "\n\n") } }
        func isBacked(_ reference: MindMapSource) -> Bool {
            sourceReferences.contains(reference)
                || (sectionBodies["\(reference.section)|\(reference.page ?? -1)"] ?? []).contains { body in
                    reference.excerpt.components(separatedBy: "\n\n").allSatisfy { body.contains($0) }
                }
        }
        let sectionLookup = Dictionary(uniqueKeysWithValues: source.sections.map { ($0.id, $0) })
        let anchors = ChapterOutline.anchors(in: source)
        let assignments = ChapterOutline.assignments(in: source, anchors: anchors)
        var inputRoot = root
        if canonical(inputRoot.title).isEmpty {
            inputRoot.title = canonical(source.centralTitle).isEmpty ? "Study concepts" : source.centralTitle
        }
        let rootKey = canonical(inputRoot.title)
        var records: [String: MindMapNode] = [:]
        var parents: [String: String] = [:]
        var order: [String] = []
        var ids = Set<UUID>()
        var removed = 0
        var reparented = 0

        func merge(_ input: MindMapNode, into node: inout MindMapNode) {
            if node.summary.isEmpty { node.summary = input.summary }
            else if !input.summary.isEmpty, input.summary != node.summary { node.notes.append(input.summary) }
            node.keyPoints = unique(node.keyPoints + input.keyPoints)
            node.definitions = unique(node.definitions + input.definitions)
            node.formulas = unique(node.formulas + input.formulas)
            node.examples = unique(node.examples + input.examples)
            node.notes = unique(node.notes + input.notes)
            var seen = Set(node.sources)
            node.sources += input.sources.filter { isBacked($0) && seen.insert($0).inserted }
            node.relationships += input.relationships
            node.importance = max(node.importance, input.importance)
        }
        func collect(_ input: MindMapNode, parent: String?, isRoot: Bool = false) {
            let key = canonical(input.title)
            guard !key.isEmpty, isRoot || DocumentTopicExtractor.isGrounded(input.title, in: sourceText) else {
                removed += 1
                // A questionable grouping label must not erase its source-supported descendants.
                for child in input.children { collect(child, parent: parent) }
                return
            }
            if var existing = records[key] {
                merge(input, into: &existing)
                records[key] = existing
                removed += 1
            } else {
                var node = input
                node.children = []
                node.title = node.title.trimmingCharacters(in: .whitespacesAndNewlines)
                node.sources = node.sources.filter { isBacked($0) }
                if node.sources.isEmpty {
                    node.sources = source.sections.filter { canonical($0.title) == key }.map(\.reference)
                }
                if !ids.insert(node.id).inserted { node.id = UUID(); ids.insert(node.id) }
                node.importance = node.importance.isFinite ? min(1, max(0, node.importance)) : 0.5
                node.confidence = node.confidence.isFinite ? min(1, max(0, node.confidence)) : 0.5
                records[key] = node
                order.append(key)
                if let parent, parent != key { parents[key] = parent }
            }
            for child in input.children { collect(child, parent: key) }
        }
        collect(inputRoot, parent: nil, isRoot: true)
        for key in order where key != rootKey {
            guard let parentKey = parents[key], parentKey != rootKey,
                  let child = records[key], let parent = records[parentKey] else { continue }
            // A term whose evidence comes from the parent's own section belongs under that parent.
            let describedInParentSection = child.sources.contains { canonical($0.section) == parentKey }
            let structural = describedInParentSection || source.sections.filter { canonical($0.title) == key }.contains { section in
                var cursor = section.parentID
                var visited = Set<String>()
                while let id = cursor, visited.insert(id).inserted, let ancestor = sectionLookup[id] {
                    if canonical(ancestor.title) == parentKey { return true }
                    cursor = ancestor.parentID
                }
                return false
            }
            let childSections = source.sections.filter { child.sources.contains($0.reference) }
            let parentSections = source.sections.filter { parent.sources.contains($0.reference) }
            let supported = relationshipScore(child: Concept(id: key, title: child.title, sections: childSections, score: 1, rationale: ""),
                                              parent: Concept(id: parentKey, title: parent.title, sections: parentSections, score: 1, rationale: "")) >= 0.7
            let outlineSupported = anchors.contains { canonical($0) == parentKey }
                && source.sections.contains { section in child.sources.contains(section.reference) && assignments[section.id].map(canonical) == parentKey }
            if !structural && !supported && !outlineSupported {
                parents[key] = rootKey
                records[key]?.confidence = min(child.confidence, 0.6)
                records[key]?.groupingRationale = "Kept at the document level because the source does not establish the proposed parent relationship."
                reparented += 1
            }
        }
        func rebuild(_ key: String, depth: Int) -> MindMapNode {
            var node = records[key]!
            node.importance = node.importance.isFinite ? min(1, max(0, node.importance)) : 0.5
            node.confidence = node.confidence.isFinite ? min(1, max(0, node.confidence)) : 0.5
            node.kind = depth == 0 ? .central : (depth == 1 ? .major : (depth > 2 ? .subconcept : .concept))
            node.children = order.filter { parents[$0] == key }.map { rebuild($0, depth: depth + 1) }
            return node
        }
        var result = rebuild(rootKey, depth: 0)
        // Refinement and validation must obey the same density guidelines as initial generation.
        func condense(_ node: inout MindMapNode, depth: Int, budget: inout Int) {
            let children = node.children
            let limit = depth == 0 ? 7 : 5
            let chosen = Set(children.enumerated().sorted {
                $0.element.importance == $1.element.importance ? $0.offset < $1.offset : $0.element.importance > $1.element.importance
            }.prefix(depth >= 4 ? 0 : min(limit, budget)).map { $0.element.id })
            node.children = children.filter { chosen.contains($0.id) }
            budget -= node.children.count
            for hidden in children where !chosen.contains(hidden.id) {
                for detail in hidden.allNodes {
                    node.notes.append("\(detail.title): \(detail.summary)")
                    merge(detail, into: &node)
                }
            }
            for index in node.children.indices { condense(&node.children[index], depth: depth + 1, budget: &budget) }
        }
        var budget = 43
        condense(&result, depth: 0, budget: &budget)
        let survivingIDs = Set(result.allNodes.map(\.id))
        func pruneRelationships(_ node: inout MindMapNode) {
            // Saved maps may predate source-only generation. Keep only supported explanations.
            node.definitions = node.definitions.filter { DocumentTopicExtractor.isGrounded($0, in: sourceText) }
            node.keyPoints = node.keyPoints.filter { DocumentTopicExtractor.isGrounded($0, in: sourceText) }
            node.examples = node.examples.filter { DocumentTopicExtractor.isGrounded($0, in: sourceText) }
            node.formulas = node.formulas.filter { DocumentTopicExtractor.isGrounded($0, in: sourceText) }
            node.notes = node.notes.filter { DocumentTopicExtractor.isGrounded($0, in: sourceText) }
            if !DocumentTopicExtractor.isGrounded(node.summary, in: sourceText) {
                node.summary = node.definitions.first ?? node.sources.first?.excerpt ?? ""
            }
            node.relationships.removeAll { !survivingIDs.contains($0.targetID) || $0.targetID == node.id || $0.evidence.isEmpty || !sourceText.contains($0.evidence) }
            for index in node.children.indices { pruneRelationships(&node.children[index]) }
        }
        pruneRelationships(&result)
        var warnings: [String] = []
        if removed > 0 { warnings.append("Consolidated or removed \(removed) duplicate or unsupported concept labels; source-supported details were retained.") }
        if reparented > 0 { warnings.append("\(reparented) relationships lacked source evidence. These concepts remain at the document level or in supporting notes.") }
        return (result, warnings)
    }

}
