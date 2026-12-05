import Foundation

// MARK: - Subject & Syllabus Catalogue

enum SubjectCatalogue {
    static let lowerSubjects: [SubjectItem] = [
        SubjectItem(id: "low_english", name: "English", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon"),
        SubjectItem(id: "low_hindi", name: "Hindi", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon", hasHindiGlyph: true),
        SubjectItem(id: "low_mathematics", name: "Mathematics", subtitleSummary: "Algebra, Geometry and Statistics", iconAssetName: "SubjectCalculatorIcon"),
        SubjectItem(id: "low_science", name: "Science", subtitleSummary: "Physics, Chemistry and Biology", iconAssetName: "SubjectFlaskIcon"),
        SubjectItem(id: "low_social_science", name: "Social Science", subtitleSummary: "History · Civics · Geography · Economics", iconAssetName: "SubjectLandmarkIcon")
    ]

    static let extraLowerLibrarySubjects: [SubjectItem] = [
        SubjectItem(id: "low_it", name: "Information Technology", subtitleSummary: "Digital Documentation & Databases", iconAssetName: "SubjectCalculatorIcon")
    ]

    static let scienceSubjects: [SubjectItem] = [
        SubjectItem(id: "sci_physics", name: "Physics", subtitleSummary: "Mechanics, Optics & Electromagnetism", iconAssetName: "SubjectAtomIcon"),
        SubjectItem(id: "sci_chemistry", name: "Chemistry", subtitleSummary: "Physical, Organic & Inorganic", iconAssetName: "SubjectFlaskIcon"),
        SubjectItem(id: "sci_mathematics", name: "Mathematics", subtitleSummary: "Calculus, Algebra & Vectors", iconAssetName: "SubjectCalculatorIcon"),
        SubjectItem(id: "sci_biology", name: "Biology", subtitleSummary: "Genetics, Physiology & Ecology", iconAssetName: "SubjectLeafIcon"),
        SubjectItem(id: "sci_english", name: "English", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon"),
        SubjectItem(id: "sci_hindi", name: "Hindi", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon", hasHindiGlyph: true)
    ]

    static let commerceSubjects: [SubjectItem] = [
        SubjectItem(id: "com_accountancy", name: "Accountancy", subtitleSummary: "Accounting, Partnership & Financial Statements", iconAssetName: "SubjectCalculatorIcon"),
        SubjectItem(id: "com_business", name: "Business Studies", subtitleSummary: "Management & Marketing", iconAssetName: "SubjectBriefcaseIcon"),
        SubjectItem(id: "com_economics", name: "Economics", subtitleSummary: "Microeconomics & Macroeconomics", iconAssetName: "SubjectChartIcon"),
        SubjectItem(id: "com_mathematics", name: "Mathematics", subtitleSummary: "Calculus, Matrices & Probability", iconAssetName: "SubjectCalculatorIcon"),
        SubjectItem(id: "com_applied_math", name: "Applied Mathematics", subtitleSummary: "Financial Math & Inference", iconAssetName: "SubjectCalculatorIcon"),
        SubjectItem(id: "com_english", name: "English", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon"),
        SubjectItem(id: "com_hindi", name: "Hindi", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon", hasHindiGlyph: true)
    ]

    static let humanitiesSubjects: [SubjectItem] = [
        SubjectItem(id: "hum_history", name: "History", subtitleSummary: "World & Indian History", iconAssetName: "SubjectBookIcon"),
        SubjectItem(id: "hum_polsci", name: "Political Science", subtitleSummary: "Constitution & World Politics", iconAssetName: "SubjectLandmarkIcon"),
        SubjectItem(id: "hum_geography", name: "Geography", subtitleSummary: "Physical & Human Geography", iconAssetName: "SubjectGlobeIcon"),
        SubjectItem(id: "hum_economics", name: "Economics", subtitleSummary: "Indian Economy & Macro", iconAssetName: "SubjectChartIcon"),
        SubjectItem(id: "hum_psychology", name: "Psychology", subtitleSummary: "Cognitive & Developmental", iconAssetName: "SubjectBrainIcon"),
        SubjectItem(id: "hum_sociology", name: "Sociology", subtitleSummary: "Indian Society & Change", iconAssetName: "SubjectPeopleIcon"),
        SubjectItem(id: "hum_english", name: "English", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon"),
        SubjectItem(id: "hum_hindi", name: "Hindi", subtitleSummary: "Literature and Language", iconAssetName: "SubjectBookIcon", hasHindiGlyph: true)
    ]

    static func subjects(for studentClass: StudentClass, stream: AcademicStream?) -> [SubjectItem] {
        guard studentClass.hasSubjects else { return [] }
        guard studentClass.requiresStream else {
            return lowerSubjects
        }
        switch stream ?? .science {
        case .science: return scienceSubjects
        case .commerce: return commerceSubjects
        case .humanities: return humanitiesSubjects
        }
    }

    static func allAvailableSubjects(for studentClass: StudentClass, stream: AcademicStream?) -> [SubjectItem] {
        let base = subjects(for: studentClass, stream: stream)
        if studentClass.hasSubjects && !studentClass.requiresStream {
            return base + extraLowerLibrarySubjects
        }
        return base
    }

    // MARK: Books and chapters
    //
    // Chapter lists come from NCERTCatalogData: the contents pages of the NCERT books
    // reprinted for 2026-27 (Class 9 uses the new NCERT books), filtered to the CBSE
    // 2026-27 syllabus. Topics are the NCERT numbered section headings where the
    // contents page prints them; otherwise a chapter has no preset topics.

    private struct Row: Decodable {
        let c: Int
        let s: String
        let d: String
        let t: String
        let ch: [[AnyDecodable]]
    }

    /// `[title, [topics]]`: decoded loosely because the pair mixes a String and an array.
    private struct AnyDecodable: Decodable {
        let string: String?
        let strings: [String]?
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            string = try? c.decode(String.self)
            strings = try? c.decode([String].self)
        }
    }

    private static let rows: [Row] = {
        guard let data = NCERTCatalogData.json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([Row].self, from: data) else { return [] }
        return decoded
    }()

    private static let bookStyles: [String: (letter: String, color: String, tint: String)] = [
        "History": ("H", "AppBookHistory", "AppBookHistoryTint"),
        "Geography": ("G", "AppBookGeography", "AppBookGeographyTint"),
        "Political Science": ("P", "AppBookPolitics", "AppBookPoliticsTint"),
        "Economics": ("E", "AppBookEconomics", "AppBookEconomicsTint"),
        "Introduction": ("S", "AppBookIntro", "AppBookIntroTint")
    ]

    static func books(for subject: SubjectItem, studentClass: StudentClass) -> [BookItem] {
        let matches = rows.filter { $0.c == studentClass.rawValue && $0.s == subject.name }
        return matches.enumerated().map { bookIndex, row in
            let bookID = "book_\(subject.id)_c\(row.c)_\(bookIndex + 1)"
            let style = bookStyles[row.d] ?? (String(row.d.prefix(1)).uppercased(), "AppBookIntro", "AppBookIntroTint")
            let chapters = row.ch.enumerated().map { idx, pair -> ChapterItem in
                let title = pair.first?.string ?? "Chapter \(idx + 1)"
                let topics = (pair.dropFirst().first?.strings ?? []).enumerated().map { t, name in
                    TopicItem(id: "\(subject.id)_c\(row.c)_b\(bookIndex + 1)_ch\(idx + 1)_t\(t + 1)", title: name)
                }
                return ChapterItem(
                    id: "\(subject.id)_c\(row.c)_b\(bookIndex + 1)_ch\(idx + 1)",
                    number: idx + 1,
                    title: title,
                    bookID: bookID,
                    subjectID: subject.id,
                    illustration: illustration(for: title, discipline: row.d),
                    topics: topics
                )
            }
            return BookItem(
                id: bookID,
                subjectID: subject.id,
                badgeLetter: style.letter,
                badgeColorHex: style.color,
                tintColorHex: style.tint,
                disciplineTitle: row.d,
                bookTitle: row.t,
                chapters: chapters
            )
        }
    }

    private static func illustration(for title: String, discipline: String) -> ChapterIllustrationKind {
        guard discipline == "History" else { return .generic }
        let lower = title.lowercased()
        if lower.contains("nationalism in india") { return .india }
        if lower.contains("nationalism in europe") { return .europe }
        if lower.contains("global world") { return .globalWorld }
        if lower.contains("industrialisation") { return .industrialisation }
        if lower.contains("print culture") { return .printCulture }
        return .generic
    }
}
