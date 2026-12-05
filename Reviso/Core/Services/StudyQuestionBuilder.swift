import Foundation
import NaturalLanguage
import UIKit

/// Questions are built around complete definitions, functions, causes, formulas, and relationships grounded in the source.
enum StudyQuestionBuilder {
    enum Kind: String { case definition, function, location, composition, purpose, cause, explanation }

    struct Point {
        let topic: String
        let ancestors: [String]
        let subject: String
        let question: String
        let answer: String
        let shortAnswer: String
        let kind: Kind
        let evidence: String
    }

    private static let spellingCache = NSCache<NSString, NSNumber>()

    private static let fragmentVerbPattern =
        #"^(?:occurs?|helps?|carries|carry|transports?|secretes?|removes?|filters?|regulates?|maintains?|controls?|protects?|prevents?|supports?|produces?|forms?|breaks?|converts?|absorbs?|provides?|supplies?|contains?|includes?|stores?|releases?|records?|opens?|pumps?|requires?|obtains?|uses?|allows?|enables?|conducts?|reflects?|refracts?|increases?|decreases?|reacts?|digests?|synthesizes?|neutralizes?|transfers?|receives?|delivers?|connects?|separates?)\b"#

    private static let verbEntries: [(pattern: String, base: String, tense: String, kind: Kind)] = [
        // Definition & meaning
        ("means|mean", "mean", "does", .definition),
        ("refers to|refer to", "refer to", "does", .definition),
        ("denotes|denote", "denote", "does", .definition),
        ("represents|represent", "represent", "does", .definition),
        ("stands for|stand for", "stand for", "does", .definition),
        // Composition
        ("consists of|consist of", "consist of", "does", .composition),
        ("comprises|comprise", "comprise", "does", .composition),
        ("contains|contain", "contain", "does", .composition),
        ("includes|include", "include", "does", .composition),
        // Cause & effect
        ("causes|cause", "cause", "does", .cause),
        ("leads to|lead to", "lead to", "does", .cause),
        ("results in|result in", "result in", "does", .cause),
        ("depends on|depend on", "depend on", "does", .cause),
        // Purpose & assistance
        ("helps in|help in", "help in", "does", .purpose),
        ("helps to|help to", "help to", "does", .purpose),
        ("helps|help", "help", "does", .purpose),
        ("aids in|aid in", "aid in", "does", .purpose),
        ("protects|protect", "protect", "does", .purpose),
        ("prevents|prevent", "prevent", "does", .purpose),
        ("supports|support", "support", "does", .purpose),
        ("enables|enable", "enable", "does", .purpose),
        ("allows|allow", "allow", "does", .purpose),
        // Core functions & processes
        ("uses|use", "use", "does", .function),
        ("absorbs|absorb", "absorb", "does", .function),
        ("carries|carry", "carry", "does", .function),
        ("transports|transport", "transport", "does", .function),
        ("removes|remove", "remove", "does", .function),
        ("releases|release", "release", "does", .function),
        ("produces|produce", "produce", "does", .function),
        ("records|record", "record", "does", .function),
        ("stores|store", "store", "does", .function),
        ("opens|open", "open", "does", .function),
        ("filters|filter", "filter", "does", .function),
        ("pumps|pump", "pump", "does", .function),
        ("requires|require", "require", "does", .function),
        ("obtains|obtain", "obtain", "does", .function),
        ("secretes|secrete", "secrete", "does", .function),
        ("occurs|occur", "occur", "does", .function),
        ("converts|convert", "convert", "does", .function),
        ("transforms|transform", "transform", "does", .function),
        ("breaks down|break down", "break down", "does", .function),
        ("digests|digest", "digest", "does", .function),
        ("synthesizes|synthesize", "synthesize", "does", .function),
        ("oxidizes|oxidize", "oxidize", "does", .function),
        ("neutralizes|neutralize", "neutralize", "does", .function),
        ("forms|form", "form", "does", .function),
        ("creates|create", "create", "does", .function),
        ("generates|generate", "generate", "does", .function),
        ("regulates|regulate", "regulate", "does", .function),
        ("controls|control", "control", "does", .function),
        ("maintains|maintain", "maintain", "does", .function),
        ("balances|balance", "balance", "does", .function),
        ("connects|connect", "connect", "does", .function),
        ("separates|separate", "separate", "does", .function),
        ("supplies|supply", "supply", "does", .function),
        ("provides|provide", "provide", "does", .function),
        ("delivers|deliver", "deliver", "does", .function),
        ("transfers|transfer", "transfer", "does", .function),
        ("receives|receive", "receive", "does", .function),
        ("reflects|reflect", "reflect", "does", .function),
        ("refracts|refract", "refract", "does", .function),
        ("conducts|conduct", "conduct", "does", .function),
        ("measures|measure", "measure", "does", .function),
        ("determines|determine", "determine", "does", .function),
        ("reacts with|react with", "react with", "does", .function),
        ("combines with|combine with", "combine with", "does", .function),
        ("increases|increase", "increase", "does", .function),
        ("decreases|decrease", "decrease", "does", .function),
        ("explains|explain", "explain", "does", .explanation),
        ("states|state", "state", "does", .explanation),
        ("shows|show", "show", "does", .explanation),
        ("demonstrates|demonstrate", "demonstrate", "does", .explanation),
        ("proves|prove", "prove", "does", .explanation),
        ("needs|need", "need", "does", .purpose),
        ("has|have", "have", "does", .composition),
        // Past-tense historical & scientific discovery verbs
        ("introduced", "introduce", "did", .explanation),
        ("founded", "found", "did", .explanation),
        ("launched", "launch", "did", .explanation),
        ("started", "start", "did", .explanation),
        ("signed", "sign", "did", .explanation),
        ("passed", "pass", "did", .explanation),
        ("led", "lead", "did", .explanation),
        ("opposed", "oppose", "did", .explanation),
        ("established", "establish", "did", .explanation),
        ("discovered", "discover", "did", .explanation),
        ("invented", "invent", "did", .explanation),
        ("proposed", "propose", "did", .explanation),
        ("formulated", "formulate", "did", .explanation),
        ("wrote", "write", "did", .explanation),
        ("developed", "develop", "did", .explanation),
        ("created", "create", "did", .explanation)
    ]

    static func points(
        in source: String,
        chapterTitle: String,
        topics: [String] = [],
        focus: FlashcardFocus = .balanced
    ) -> [Point] {
        guard UploadedStudyContent.isReadable(source) else { return [] }
        let text = StudyTextNormalizer.clean(source)
        let document = MindMapDocumentUnderstanding.read(text, title: chapterTitle, chapterTitle: chapterTitle)
        let byID = Dictionary(uniqueKeysWithValues: document.sections.map { ($0.id, $0) })

        // Protect heading words and terms repeated at least twice in the source as domain vocabulary.
        let headingWords = Set(document.sections.filter { $0.level > 0 }.flatMap { words($0.title) })
        var termFrequency: [String: Int] = [:]
        for token in words(text) where token.count > 3 {
            termFrequency[token, default: 0] += 1
        }
        let repeatedDomainTerms = Set(termFrequency.filter { $0.value >= 2 }.keys)
        let vocabulary = headingWords.union(repeatedDomainTerms)

        let outlineAnchors = ChapterOutline.anchors(in: document)
        let outline = ChapterOutline.assignments(in: document, anchors: outlineAnchors)
        var result: [Point] = []
        var seen = Set<String>()

        for section in document.sections {
            var ancestry: [String] = [section.title]
            var parent = section.parentID
            var visited = Set<String>()
            while let id = parent, visited.insert(id).inserted, let item = byID[id] {
                ancestry.append(item.title)
                parent = item.parentID
            }

            if !topics.isEmpty, !topics.contains(where: { query in
                (ancestry + section.paragraphs).contains { StudyTextNormalizer.supports(query, in: $0) }
            }) { continue }

            var topic = resolvedTopic(for: section, ancestry: ancestry, chapterTitle: chapterTitle)
            if let anchor = outline[section.id] {
                ancestry.append(anchor)
                if words(topic).count == 1, topic.lowercased().hasSuffix("ic") {
                    topic += " " + anchor.lowercased()
                }
            }

            let isSupporting = MindMapDocumentUnderstanding.isSupportingHeading(section.title)
                || section.title == "Source notes"
            let rawSectionSubject = ChapterOutline.title(section.title)
            let contextCandidate = isSupporting ? topic : rawSectionSubject
            let context = validSubject(contextCandidate) && !contextCandidate.hasSuffix("?")
                && !ChapterOutline.sameTitle(contextCandidate, "Source notes")
                ? contextCandidate : nil

            var sectionPointCount = 0
            var unmatchedParagraphs: [String] = []

            for paragraph in section.paragraphs {
                let rawSentence = StudyTextNormalizer.sentence(paragraph)
                if MindMapDocumentUnderstanding.isFormula(rawSentence) {
                    if !isSupporting, let context, !rawSentence.isEmpty,
                       rawSentence.count <= 180,
                       seen.insert(MindMapDocumentUnderstanding.key("formula:" + context + ":" + rawSentence)).inserted {
                        let q = "What is the formula or equation for \(lowerFirst(context))?"
                        if seen.insert(MindMapDocumentUnderstanding.key(q)).inserted {
                            result.append(Point(
                                topic: topic,
                                ancestors: ancestry,
                                subject: context,
                                question: q,
                                answer: rawSentence,
                                shortAnswer: rawSentence,
                                kind: .explanation,
                                evidence: rawSentence
                            ))
                            sectionPointCount += 1
                        }
                    }
                    continue
                }

                var paragraphMatched = false
                for sentence in sentences(paragraph) {
                    var input = sentence
                    let isFragment = sentence.range(of: fragmentVerbPattern, options: [.regularExpression, .caseInsensitive]) != nil
                    if isFragment, let context { input = context + " " + lowerFirst(sentence) }

                    if var point = makePoint(input, topic: topic, ancestry: ancestry, context: context),
                       isClear(point.answer, vocabulary: vocabulary.union(words(point.subject))),
                       seen.insert(MindMapDocumentUnderstanding.key(point.question)).inserted {
                        if isFragment {
                            point = Point(
                                topic: point.topic,
                                ancestors: point.ancestors,
                                subject: point.subject,
                                question: point.question,
                                answer: sentence,
                                shortAnswer: point.shortAnswer,
                                kind: point.kind,
                                evidence: sentence
                            )
                        }
                        result.append(point)
                        sectionPointCount += 1
                        paragraphMatched = true
                    }
                }
                if !paragraphMatched {
                    unmatchedParagraphs.append(rawSentence)
                }
            }

            // Capture explicit Term: Explanation or descriptive heading/bullet pairs that lack a top-level verb.
            if !isSupporting, section.level > 0, let context, !unmatchedParagraphs.isEmpty {
                for candidate in unmatchedParagraphs {
                    let cleanCandidate = trim(candidate)
                    let tokenCount = words(cleanCandidate).count
                    guard tokenCount >= 3, candidate.count <= 260,
                          !candidate.hasSuffix("?"),
                          !MindMapDocumentUnderstanding.isFormula(candidate),
                          isClear(candidate, vocabulary: vocabulary.union(words(context))) else { continue }

                    if let listQuestion = structuredListQuestion(for: context) {
                        let q = "\(listQuestion) (\(sectionPointCount + 1))"
                        let plainQ = sectionPointCount == 0 ? listQuestion : q
                        if seen.insert(MindMapDocumentUnderstanding.key(plainQ)).inserted {
                            result.append(Point(
                                topic: topic,
                                ancestors: ancestry,
                                subject: context,
                                question: plainQ,
                                answer: candidate,
                                shortAnswer: candidate,
                                kind: .purpose,
                                evidence: candidate
                            ))
                            sectionPointCount += 1
                            continue
                        }
                    }

                    // For inline `Term: definition phrase` pairs, turn the first unmatched description into a definition card.
                    if sectionPointCount == 0 {
                        let plural = isLikelyPlural(context)
                        let q = "What \(plural ? "are" : "is") \(lowerFirst(context))?"
                        if q.count <= 150, seen.insert(MindMapDocumentUnderstanding.key(q)).inserted {
                            result.append(Point(
                                topic: topic,
                                ancestors: ancestry,
                                subject: context,
                                question: q,
                                answer: candidate,
                                shortAnswer: candidate,
                                kind: .definition,
                                evidence: candidate
                            ))
                            sectionPointCount += 1
                        }
                    }
                }
            }

            // Existing questions in notes are useful when the following explanation is readable.
            if topic.hasSuffix("?"), let answer = section.paragraphs.map(StudyTextNormalizer.sentence).first,
               words(answer).count >= 5, isClear(answer, vocabulary: vocabulary),
               seen.insert(MindMapDocumentUnderstanding.key(topic)).inserted {
                result.append(Point(
                    topic: ancestry.dropFirst().first ?? chapterTitle,
                    ancestors: ancestry,
                    subject: topic,
                    question: topic,
                    answer: answer,
                    shortAnswer: answer,
                    kind: .explanation,
                    evidence: answer
                ))
            }
        }

        let names = Set(
            result.map(\.subject)
                + document.sections.filter { $0.level > 0 && words($0.title).count <= 3 }
                    .map { ChapterOutline.title($0.title) }
        )
        result = result.map { point in
            let objectHead = point.shortAnswer.components(separatedBy: " which ").first ?? point.shortAnswer
            guard point.question.contains(" contain?"),
                  let entity = names.filter({
                      $0 != point.subject && words($0).count <= 3
                          && StudyTextNormalizer.supports($0, in: objectHead)
                  }).max(by: { $0.count < $1.count }),
                  let range = point.shortAnswer.range(of: entity, options: .caseInsensitive) else { return point }
            let object = String(point.shortAnswer[range.lowerBound...])
            return Point(
                topic: point.topic,
                ancestors: point.ancestors,
                subject: point.subject,
                question: point.question,
                answer: object,
                shortAnswer: entity,
                kind: point.kind,
                evidence: point.evidence
            )
        }
        return prioritized(result, focus: focus)
    }

    static func flashcards(
        chapter: ChapterItem,
        text: String,
        count: Int,
        topics: [String] = [],
        focus: FlashcardFocus = .balanced
    ) -> [FlashcardItem] {
        points(in: text, chapterTitle: chapter.title, topics: topics, focus: focus)
            .prefix(max(0, count))
            .enumerated()
            .map { index, point in
                FlashcardItem(
                    id: UUID(),
                    chapterID: chapter.id,
                    topicTitle: point.topic,
                    question: point.question,
                    answer: point.shortAnswer,
                    keyPoints: [point.shortAnswer],
                    tintIndex: index % 4,
                    generationVersion: 2,
                    nextReviewAt: Date()
                )
            }
    }

    static func quiz(
        chapter: ChapterItem,
        text: String,
        count: Int,
        topicQuery: String? = nil,
        harder: Bool = false
    ) -> [QuizQuestionItem] {
        let pool = points(in: text, chapterTitle: chapter.title, focus: harder ? .examFocused : .balanced)
        let query = topicQuery.flatMap { $0 == chapter.title || $0 == "Uploaded material" ? nil : $0 }
        var selected = pool.filter { point in
            query == nil || (point.ancestors + [point.subject, point.evidence]).contains { StudyTextNormalizer.supports(query!, in: $0) }
        }
        if harder {
            selected.sort {
                harderPriority($0) > harderPriority($1)
            }
        }

        var questions: [QuizQuestionItem] = []
        for point in selected where questions.count < max(0, count) {
            guard point.kind != .explanation, words(point.shortAnswer).count <= 35 else { continue }
            let lowerShort = point.shortAnswer.lowercased()
            let nominalDefinition = words(point.shortAnswer).count >= 3 && [
                "a ", "an ", "the ", "process ", "system ", "organ ", "organs ", "structure ", "structures ",
                "substance ", "substances ", "pigment ", "tissue ", "tissues ", "cell ", "cells ",
                "unit ", "units ", "device ", "compound ", "reaction ", "organisms ", "vessels "
            ].contains(where: { lowerShort.hasPrefix($0) })
            let identifiesTerm = point.kind == .definition && words(point.subject).count <= 5 && nominalDefinition
            let correct = identifiesTerm ? capitalized(ChapterOutline.title(point.subject)) : point.shortAnswer
            let questionText = identifiesTerm ? "Which term describes \(lowerFirst(point.shortAnswer))?" : point.question
            var choices = [correct]

            let primaryDistractors = pool.filter { other in
                other.kind == point.kind && isDistinctCandidate(other, from: point)
            }
            let fallbackDistractors = pool.filter { other in
                other.kind != point.kind && other.kind != .explanation && isDistinctCandidate(other, from: point)
            }

            let orderedPrimary = harder
                ? primaryDistractors.sorted { topicAffinity($0, to: point) > topicAffinity($1, to: point) }
                : primaryDistractors
            let orderedFallback = harder
                ? fallbackDistractors.sorted { topicAffinity($0, to: point) > topicAffinity($1, to: point) }
                : fallbackDistractors

            let isList = point.shortAnswer.contains(" and ") || point.shortAnswer.contains(",") || point.shortAnswer.contains("&")

            func appendChoices(from candidates: [Point], strictListMatch: Bool) {
                for other in candidates {
                    let alternative = identifiesTerm && other.kind == .definition
                        ? capitalized(ChapterOutline.title(other.subject))
                        : other.shortAnswer
                    if strictListMatch, point.kind == .composition, isList,
                       !alternative.contains(" and ") && !alternative.contains(",") && !alternative.contains("&") { continue }
                    if !identifiesTerm && point.kind != .location && words(alternative).count < 2 { continue }
                    if identifiesTerm && (StudyTextNormalizer.supports(alternative, in: correct) || StudyTextNormalizer.supports(correct, in: alternative)) { continue }
                    if !identifiesTerm {
                        let correctWords = words(correct).count
                        let altWords = words(alternative).count
                        if correctWords <= 3 && altWords > 10 { continue }
                        if correctWords >= 6 && altWords < 2 { continue }
                    }
                    guard !choices.contains(where: { MindMapDocumentUnderstanding.key($0) == MindMapDocumentUnderstanding.key(alternative) }) else { continue }
                    choices.append(alternative)
                    if choices.count == 4 { break }
                }
            }

            appendChoices(from: orderedPrimary, strictListMatch: true)
            if choices.count < 4 {
                appendChoices(from: orderedFallback, strictListMatch: false)
            }

            guard choices.count >= 2 else { continue }
            // Shuffle: a fixed rotation (A, B, C, D, A...) lets students guess the answer from the pattern.
            let placed = ContentQuality.shuffledOptions(correct: correct, distractors: Array(choices.dropFirst()))
            choices = placed.options
            let correctIndex = placed.correctIndex
            questions.append(QuizQuestionItem(
                id: UUID(),
                chapterID: chapter.id,
                topicTitle: point.topic,
                question: questionText,
                options: choices,
                correctIndex: correctIndex,
                explanation: point.answer,
                generationVersion: 2
            ))
        }
        return questions
    }

    static func explainPrompt(chapter: ChapterItem, text: String, sourceID: UUID, topicQuery: String?) throws -> ExplainPromptItem {
        _ = try UploadedStudyContent.requireText(text)
        let topic = topicQuery == "Uploaded material" ? nil : topicQuery
        let selected = Array(points(
            in: text,
            chapterTitle: chapter.title,
            topics: topic.flatMap { $0 == chapter.title ? nil : [$0] } ?? [],
            focus: .keyConcepts
        ).prefix(5))
        guard !selected.isEmpty else { throw UploadedStudyError.insufficientContent }
        let title = topic ?? chapter.title
        return ExplainPromptItem(
            id: UUID(),
            chapterID: chapter.id,
            topicTitle: title,
            question: "Explain \(title) in your own words.\n\n" + selected.map { "• \($0.question)" }.joined(separator: "\n"),
            keyIdeas: selected.enumerated().map { index, point in
                let contentKeywords = Array(MindMapDocumentUnderstanding.tokens(point.shortAnswer + " " + point.subject)).sorted()
                let fallbackKeywords = words(point.shortAnswer).filter { $0.count > 3 }
                return ExplainKeyIdea(
                    id: "idea_\(index)",
                    title: point.subject,
                    keywords: contentKeywords.isEmpty ? fallbackKeywords : contentKeywords
                )
            },
            sampleSummary: selected.map(\.answer).joined(separator: "\n\n"),
            suggestedCards: selected.enumerated().map { index, point in
                SuggestedCardTemplate(
                    id: "card_\(index)",
                    label: point.topic,
                    question: point.question,
                    answer: point.answer,
                    keyPoints: [point.shortAnswer]
                )
            },
            sourceDocumentID: sourceID,
            generationVersion: 2
        )
    }

    // MARK: - Point Construction

    private static func makePoint(_ input: String, topic: String, ancestry: [String], context: String?) -> Point? {
        let sentence = StudyTextNormalizer.sentence(input)
        guard words(sentence).count >= 3, sentence.count <= 500, !sentence.hasSuffix("?"),
              !MindMapDocumentUnderstanding.isFormula(sentence) else { return nil }

        // Strip a leading adverbial/time/place clause (e.g. "In plants, ...") so the core subject-verb clause parses cleanly.
        let clause = stripLeadingContextClause(sentence)
        if let point = parseClause(clause, fullSentence: sentence, topic: topic, ancestry: ancestry, context: context) {
            return point
        }
        if clause != sentence {
            return parseClause(sentence, fullSentence: sentence, topic: topic, ancestry: ancestry, context: context)
        }
        return nil
    }

    private static func parseClause(
        _ clause: String,
        fullSentence: String,
        topic: String,
        ancestry: [String],
        context: String?
    ) -> Point? {
        func point(_ subject: String, _ question: String, _ short: String, _ kind: Kind) -> Point? {
            let cleanSubject = trim(subject)
            let cleanShort = trim(short)
            guard validSubject(cleanSubject), !cleanShort.isEmpty, question.count <= 150,
                  !cleanShort.lowercased().hasPrefix("if "),
                  !["and", "or", "the", "of", "to", "in", "is", "are", "a", "an"].contains(words(cleanShort).last ?? "") else { return nil }
            let resolvedTopic = (topic == "Source notes" || MindMapDocumentUnderstanding.isSupportingHeading(topic))
                ? cleanSubject : topic
            return Point(
                topic: resolvedTopic,
                ancestors: ancestry,
                subject: cleanSubject,
                question: question,
                answer: fullSentence,
                shortAnswer: capitalized(cleanShort),
                kind: kind,
                evidence: fullSentence
            )
        }

        if let parts = captures(#"^(.+?)\s+(?:is|are)\s+(?:called|known as|defined as|termed as|termed)(?:\s+as)?\s+([^.!?]+)[.!]?$"#, clause), parts.count == 2 {
            let left = resolveAnaphora(trim(parts[0]), context: context)
            let right = trim(parts[1])
            // If left is short (e.g. "ATP") and right is a descriptive phrase ("the energy currency..."), ask about left; otherwise ask about right.
            if words(left).count <= 3 && words(right).count > words(left).count + 1 {
                let plural = isLikelyPlural(left)
                return point(left, "What \(plural ? "are" : "is") \(lowerFirst(left)) known as?", right, .definition)
            }
            let plural = isLikelyPlural(right)
            return point(right, "What \(plural ? "are" : "is") \(lowerFirst(right))?", left, .definition)
        }

        if let parts = captures(#"^(?:There are|The)\s+(?:\w+\s+)?(?:main\s+)?(modes|types|kinds|stages|steps|components|parts|forms|factors)\s+of\s+([^,:–-]+)[,:–-]\s*(.+)$"#, clause) {
            return point(parts[1], "What are the \(parts[0].lowercased()) of \(lowerFirst(trim(parts[1])))?", parts[2], .composition)
        }

        if let parts = captures(#"^(.+?)\s+(is|are)\s+(.+)$"#, clause) {
            var subject = trim(parts[0])
            let verb = parts[1].lowercased()
            let predicate = trim(parts[2])
            subject = resolveAnaphora(subject, context: context)
            guard validSubject(subject) else { return nil }

            if let causal = captures(#"^(.+?)\s+(?:because|since|as a result of)\s+(.+)$"#, predicate) {
                let condition = causal[0].components(separatedBy: " even if ").first ?? causal[0]
                return point(subject, "Why \(verb) \(lowerFirst(subject)) \(trim(condition))?", causal[1], .cause)
            }
            if let causedBy = captures(#"^(?:caused by|due to)\s+(.+)$"#, predicate) {
                return point(subject, "What causes \(lowerFirst(subject))?", causedBy[0], .cause)
            }
            if let location = captures(#"^(?:present|found|located|situated)\s+(?:in|on|at)\s+(.+)$"#, predicate) {
                guard location[0].range(of: #"\b(?:absorbs|uses|contains|performs|requires)\b"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
                return point(subject, "Where \(verb) \(lowerFirst(subject)) found?", location[0], .location)
            }
            if let purpose = captures(#"^(?:used|utilised|utilized|required|needed)\s+(?:for|to)\s+(.+)$"#, predicate) {
                return point(subject, "What \(verb) \(lowerFirst(subject)) used for?", purpose[0], .purpose)
            }
            if let responsible = captures(#"^(?:responsible|essential|important|necessary)\s+for\s+(.+)$"#, predicate) {
                return point(subject, "What \(verb) \(lowerFirst(subject)) important for?", responsible[0], .purpose)
            }
            if let composed = captures(#"^(?:composed|made up|made|formed)\s+(?:of|from)\s+(.+)$"#, predicate) {
                return point(subject, "What \(verb) \(lowerFirst(subject)) made of?", composed[0], .composition)
            }
            if let classified = captures(#"^(?:divided|classified|categorised|categorized|grouped)\s+into\s+(.+)$"#, predicate) {
                return point(subject, "How \(verb) \(lowerFirst(subject)) classified?", classified[0], .composition)
            }
            if let converted = captures(#"^(?:converted|transformed|broken down|changed|oxidised|oxidized|reduced)\s+into\s+(.+)$"#, predicate) {
                return point(subject, "What \(verb) \(lowerFirst(subject)) converted into?", converted[0], .function)
            }
            if let measured = captures(#"^(?:measured|expressed)\s+(?:in|by|using)\s+(.+)$"#, predicate) {
                return point(subject, "How \(verb) \(lowerFirst(subject)) measured?", measured[0], .definition)
            }

            guard !predicate.lowercased().hasPrefix("an important"),
                  !predicate.lowercased().hasPrefix("essential even"),
                  !(subject.lowercased().hasPrefix("the process ") && predicate.lowercased().contains("called")) else { return nil }

            let cleanedPredicate = predicate.replacingOccurrences(
                of: #"^(?:also|often|usually|generally|commonly|mainly)\s+"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            guard words(cleanedPredicate).count >= 2 else { return nil }
            let lowerPred = cleanedPredicate.lowercased()
            guard !["not ", "very ", "quite ", "so ", "too "].contains(where: { lowerPred.hasPrefix($0) }) else { return nil }
            return point(subject, "What \(verb) \(lowerFirst(subject))?", cleanedPredicate, .definition)
        }

        for entry in verbEntries {
            if let parts = captures("^(.+?)\\s+(?:\(entry.pattern))\\s+(.+)$", clause) {
                var subject = trim(parts[0])
                subject = resolveAnaphora(subject, context: context)
                guard validSubject(subject) else { continue }
                let object = trim(parts[1])
                guard !object.isEmpty, words(object).count >= 1 else { continue }
                if entry.base == "have", ["been", "to"].contains(words(object).first ?? "") { continue }

                let auxiliary = entry.tense == "did"
                    ? "did"
                    : (isLikelyPlural(subject) ? "do" : "does")

                if let condition = captures(#"^(?:only\s+)?when\s+(.+)$"#, object) {
                    return point(subject, "When \(auxiliary) \(lowerFirst(subject)) \(entry.base)?", condition[0], .explanation)
                }
                if entry.base == "occur" {
                    if let place = captures(#"^(?:in|on|at)\s+(.+)$"#, object) {
                        return point(subject, "Where \(auxiliary) \(lowerFirst(subject)) occur?", place[0], .location)
                    }
                    continue
                }
                if entry.base == "help to" {
                    return point(subject, "What \(auxiliary) \(lowerFirst(subject)) help to do?", object, entry.kind)
                }
                if let intoParts = captures(#"^(.+?)\s+into\s+(.+)$"#, object),
                   ["convert", "transform", "break down"].contains(entry.base) {
                    return point(subject, "What \(auxiliary) \(lowerFirst(subject)) \(entry.base) \(trim(intoParts[0])) into?", intoParts[1], entry.kind)
                }
                return point(subject, "What \(auxiliary) \(lowerFirst(subject)) \(entry.base)?", object, entry.kind)
            }
        }

        return nil
    }

    // MARK: - Helpers

    private static func resolvedTopic(
        for section: MindMapSourceSection,
        ancestry: [String],
        chapterTitle: String
    ) -> String {
        if section.title == "Source notes" || ChapterOutline.sameTitle(section.title, chapterTitle) {
            return chapterTitle
        }
        if MindMapDocumentUnderstanding.isSupportingHeading(section.title) {
            if let parentTitle = ancestry.dropFirst().first(where: {
                $0 != "Source notes" && !MindMapDocumentUnderstanding.isSupportingHeading($0)
            }) {
                return ChapterOutline.title(parentTitle)
            }
            return chapterTitle
        }
        return ChapterOutline.title(section.title)
    }

    private static func structuredListQuestion(for heading: String) -> String? {
        let lower = heading.lowercased()
        let patterns: [(prefix: String, questionPrefix: String)] = [
            ("functions of ", "What is a key function of "),
            ("function of ", "What is a key function of "),
            ("properties of ", "What is a property of "),
            ("characteristics of ", "What is a characteristic of "),
            ("features of ", "What is a key feature of "),
            ("uses of ", "What is a use of "),
            ("causes of ", "What is a cause of "),
            ("effects of ", "What is an effect of "),
            ("advantages of ", "What is an advantage of "),
            ("disadvantages of ", "What is a disadvantage of "),
            ("importance of ", "Why is ")
        ]
        for (prefix, qPrefix) in patterns where lower.hasPrefix(prefix) {
            let subject = trim(String(heading.dropFirst(prefix.count)))
            guard !subject.isEmpty else { return nil }
            if prefix == "importance of " {
                return "\(qPrefix)\(lowerFirst(subject)) important?"
            }
            return "\(qPrefix)\(lowerFirst(subject))?"
        }
        return nil
    }

    private static func stripLeadingContextClause(_ sentence: String) -> String {
        guard let comma = sentence.firstIndex(of: ",") else { return sentence }
        let prefix = String(sentence[..<comma]).trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = prefix.lowercased()
        let starters = ["in ", "during ", "at ", "on ", "under ", "after ", "before ", "within ", "through ", "among ", "without ", "for ", "to ", "while ", "whenever "]
        guard starters.contains(where: { lower.hasPrefix($0) }),
              prefix.count <= 60,
              words(prefix).count <= 8 else { return sentence }
        let rest = String(sentence[sentence.index(after: comma)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return words(rest).count >= 3 ? rest : sentence
    }

    private static func resolveAnaphora(_ subject: String, context: String?) -> String {
        guard let context else { return subject }
        let lower = subject.lowercased()
        let pronouns: Set<String> = [
            "it", "they", "this", "these", "this process", "this reaction",
            "this movement", "this law", "this phenomenon", "this method"
        ]
        return pronouns.contains(lower) ? context : subject
    }

    private static func isLikelyPlural(_ subject: String) -> Bool {
        let lower = subject.lowercased()
        if lower.contains(" and ") { return true }
        return lower.hasSuffix("s") && !["ss", "sis", "us", "is", "as", "ns"].contains(where: { lower.hasSuffix($0) })
    }

    private static func isDistinctCandidate(_ other: Point, from point: Point) -> Bool {
        other.subject.caseInsensitiveCompare(point.subject) != .orderedSame
            && words(other.shortAnswer).count <= 35
            && !StudyTextNormalizer.supports(other.shortAnswer, in: point.answer)
            && !StudyTextNormalizer.supports(point.shortAnswer, in: other.answer)
    }

    private static func topicAffinity(_ candidate: Point, to target: Point) -> Int {
        if candidate.topic.caseInsensitiveCompare(target.topic) == .orderedSame { return 2 }
        if !Set(candidate.ancestors).intersection(target.ancestors).isEmpty { return 1 }
        return 0
    }

    private static func harderPriority(_ point: Point) -> Int {
        let base: Int
        switch point.kind {
        case .cause: base = 5
        case .purpose: base = 4
        case .function: base = 4
        case .composition: base = 3
        case .location: base = 2
        case .definition: base = 1
        case .explanation: base = 0
        }
        return base + min(3, words(point.shortAnswer).count / 6)
    }

    private static func prioritized(_ points: [Point], focus: FlashcardFocus) -> [Point] {
        var order: [String] = []
        var groups: [String: [Point]] = [:]
        for point in points {
            if groups[point.topic] == nil { order.append(point.topic) }
            groups[point.topic, default: []].append(point)
        }
        if focus != .balanced {
            for key in order {
                groups[key]?.sort { lhs, rhs in
                    focusScore(lhs, focus: focus) > focusScore(rhs, focus: focus)
                }
            }
        }
        var result: [Point] = []
        var index = 0
        while result.count < points.count {
            for key in order where (groups[key]?.count ?? 0) > index {
                result.append(groups[key]![index])
            }
            index += 1
        }
        return result
    }

    private static func focusScore(_ point: Point, focus: FlashcardFocus) -> Int {
        switch focus {
        case .balanced:
            return 0
        case .keyConcepts:
            switch point.kind {
            case .definition: return 5
            case .composition: return 4
            case .location: return 3
            case .function: return 2
            case .purpose, .cause: return 1
            case .explanation: return 0
            }
        case .examFocused:
            switch point.kind {
            case .cause, .purpose: return 5
            case .function: return 4
            case .explanation: return 3
            case .composition: return 3
            case .location: return 2
            case .definition: return 1
            }
        }
    }

    static func sentences(_ text: String) -> [String] {
        var values: [String] = []
        for rawBlock in text.components(separatedBy: .newlines) {
            let block = rawBlock.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !block.isEmpty else { continue }
            for sub in block.components(separatedBy: ";") {
                let cleanedSub = sub.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanedSub.isEmpty else { continue }
                let tokenizer = NLTokenizer(unit: .sentence)
                tokenizer.string = cleanedSub
                var found = false
                tokenizer.enumerateTokens(in: cleanedSub.startIndex..<cleanedSub.endIndex) { range, _ in
                    let sentence = StudyTextNormalizer.sentence(String(cleanedSub[range]))
                    if !sentence.isEmpty {
                        values.append(sentence)
                        found = true
                    }
                    return true
                }
                if !found {
                    let sentence = StudyTextNormalizer.sentence(cleanedSub)
                    if !sentence.isEmpty { values.append(sentence) }
                }
            }
        }
        return values.isEmpty ? [StudyTextNormalizer.sentence(text)] : values
    }

    private static func validSubject(_ text: String) -> Bool {
        let tokens = words(text)
        guard !tokens.isEmpty, tokens.count <= 9, text.count <= 90,
              !text.contains(":"), !text.contains("?"), !text.contains("…"), !text.contains(","),
              text.range(of: #"[.!\"@<>]"#, options: .regularExpression) == nil else { return false }
        guard !["of", "in", "and", "or", "the", "to", "from", "with", "by", "for"].contains(tokens.last ?? "") else { return false }
        let forbidden: Set<String> = [
            "it", "they", "there", "this", "these", "those", "some", "other", "few", "such",
            "which", "what", "we", "you", "if", "i", "that", "who", "whom", "whose",
            "many", "several", "various", "different", "all", "most", "both", "each", "every",
            "any", "more", "no", "to", "as", "so", "thus", "hence", "therefore", "however", "moreover", "also"
        ]
        let clauseMarkers: Set<String> = ["which", "since", "is", "are", "that", "who", "whom", "whose", "where", "when", "because"]
        return !forbidden.contains(tokens[0]) && clauseMarkers.isDisjoint(with: tokens)
    }

    private static func isClear(_ text: String, vocabulary: Set<String>) -> Bool {
        if text.contains("..") { return false }
        let rawWords = text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let checkedTokens = rawWords.filter { raw in
            let lower = raw.lowercased()
            guard lower.count > 3, !vocabulary.contains(lower) else { return false }
            // Proper nouns, acronyms, and alphanumeric formulas (CO2, H2SO4, 1919) are valid domain tokens.
            if raw.contains(where: \.isNumber) { return false }
            if raw.first?.isUppercase == true { return false }
            return true
        }.map { $0.lowercased() }

        guard !checkedTokens.isEmpty else { return true }
        let languages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        guard !languages.isEmpty else { return true }
        let checker = UITextChecker()
        var unknown = 0
        for token in checkedTokens {
            let key = token as NSString
            let valid: Bool
            if let cached = spellingCache.object(forKey: key) {
                valid = cached.boolValue
            } else {
                valid = languages.contains { lang in
                    checker.rangeOfMisspelledWord(
                        in: token,
                        range: NSRange(location: 0, length: key.length),
                        startingAt: 0,
                        wrap: false,
                        language: lang
                    ).location == NSNotFound
                }
                spellingCache.setObject(NSNumber(value: valid), forKey: key)
            }
            if !valid { unknown += 1 }
        }
        if unknown == 0 { return true }
        if checkedTokens.count <= 2 && unknown == checkedTokens.count && checkedTokens.contains(where: { $0.count >= 7 }) {
            return false
        }
        return !(unknown >= 2 && unknown * 2 >= checkedTokens.count)
    }

    private static func captures(_ pattern: String, _ text: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) else { return nil }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    private static func words(_ text: String) -> [String] {
        MindMapDocumentUnderstanding.key(text).split(separator: " ").map(String.init)
    }

    private static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n.,:;–-\"“”"))
    }

    private static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    private static func lowerFirst(_ text: String) -> String {
        if text.prefix(3) == text.prefix(3).uppercased() { return text }
        return text.prefix(1).lowercased() + text.dropFirst()
    }
}
