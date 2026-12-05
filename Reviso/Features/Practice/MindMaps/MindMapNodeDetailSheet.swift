import SwiftUI

struct MindMapNodeDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @State var node: MindMapNode
    let map: MindMapDocument
    let chapter: ChapterItem
    let subjectName: String
    let sourceNote: StudyNoteDocument?
    var onUpdate: ((MindMapNode) -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    @State private var question = ""
    @State private var answer = ""
    @State private var isWorking = false
    @State private var showSource = false
    @State private var showEditor = false
    @State private var cards: [FlashcardItem] = []
    @State private var quizzes: [QuizQuestionItem] = []
    @State private var showCards = false
    @State private var showQuiz = false

    private var context: String { sourceNote?.extractedText ?? "" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(node.kind == .major ? "MAJOR CONCEPT" : "CONCEPT DETAILS")
                                .font(.system(size: 11, weight: .bold)).foregroundStyle(Color.appPrimary)
                            Text(node.title).font(.appTitle(.bold))
                            if !node.summary.isEmpty { Text(node.summary).font(.system(size: 16)).textSelection(.enabled) }
                        }
                        Spacer()
                        if onUpdate != nil {
                            Button("Edit", systemImage: "pencil") { showEditor = true }.font(.appLabel(.bold))
                        }
                    }
                    if node.confidence < 0.9 {
                        Label("Inferred grouping — check the linked source when revising.", systemImage: "info.circle")
                            .font(.system(size: 12)).foregroundStyle(Color.appSecondaryText)
                    }
                    section("Key points", items: node.keyPoints)
                    section("Definitions", items: node.definitions)
                    section("Formulas", items: node.formulas, monospaced: true)
                    section("Examples", items: node.examples)
                    if !node.children.isEmpty {
                        section("Related concepts", items: node.children.map(\.title))
                    }
                    if !node.relationships.isEmpty {
                        section("Connections", items: node.relationships.compactMap { relation in
                            map.fullRootNode.node(id: relation.targetID).map { "\(relation.label): \($0.title)\n\(relation.evidence)" }
                        })
                    }
                    if !node.groupingRationale.isEmpty {
                        DisclosureGroup("Why this concept is grouped here") {
                            Text(node.groupingRationale).font(.system(size: 13)).padding(.top, 8)
                        }
                    }
                    if !node.notes.isEmpty {
                        DisclosureGroup("Supporting notes (\(node.notes.count))") {
                            section("", items: node.notes)
                        }
                    }
                    if !node.sources.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Source references").font(.system(size: 18, weight: .bold))
                            ForEach(Array(node.sources.enumerated()), id: \.offset) { _, source in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "doc.text")
                                    Text((source.page.map { "Page \($0) · " } ?? "") + source.section)
                                }.font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Learn this concept").font(.system(size: 18, weight: .bold))
                        HStack(spacing: 12) {
                            Button("Explain concept", systemImage: "sparkles") { explain() }
                            Button("Open source notes", systemImage: "doc.text.magnifyingglass") { showSource = true }
                        }
                        HStack(spacing: 12) {
                            Button("Generate flashcards", systemImage: "rectangle.stack") { generateCards() }
                            Button("Practice this topic", systemImage: "questionmark.circle") { generateQuiz() }
                        }
                        HStack {
                            TextField("Ask a question about \(node.title)", text: $question, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                            Button { ask() } label: { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                                .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .accessibilityLabel("Ask question")
                        }
                        if isWorking { ProgressView("Preparing from your source…") }
                        if !answer.isEmpty { Text(answer).font(.system(size: 14)).textSelection(.enabled) }
                    }
                    .buttonStyle(.bordered).tint(Color.appPrimaryDeep)
                    .disabled(isWorking || context.isEmpty)
                    if let onDelete, node.id != map.fullRootNode.id {
                        Button("Remove concept", role: .destructive) { onDelete(); dismiss() }.font(.system(size: 13))
                    }
                }.padding(28)
            }
            .background(Color.appBackground)
            .foregroundStyle(Color.appHeading)
            .navigationTitle("Concept")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showSource) {
                MindMapSourceNotesSheet(title: map.sourceDocumentName, references: node.sources, sourceNote: sourceNote)
            }
            .sheet(isPresented: $showEditor) {
                MindMapNodeEditor(node: node, parentTitle: map.rootConcept) { title, summary in
                    node.title = title; node.summary = summary; onUpdate?(node)
                }
            }
            .fullScreenCover(isPresented: $showCards) {
                NavigationStack { FlashcardPracticeView(subjectName: subjectName, subjectID: chapter.subjectID, chapter: chapter, cards: cards) }
            }
            .fullScreenCover(isPresented: $showQuiz) {
                NavigationStack { QuizPracticeView(subjectName: subjectName, subjectID: chapter.subjectID, chapter: chapter, questions: quizzes) }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func section(_ title: String, items: [String], monospaced: Bool = false) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !title.isEmpty { Text(title).font(.system(size: 18, weight: .bold)) }
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Text(item).font(.system(size: 14, design: monospaced ? .monospaced : .default))
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                        .padding(12).background(Color.appSurface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func explain() {
        question = "Explain " + node.title
        ask()
    }

    private func ask() {
        isWorking = true
        Task {
            let result = await AppleIntelligenceService.answerStudyQuestion(question: question, chapterTitle: node.title, notesContext: context)
            answer = result.answer; isWorking = false
        }
    }

    private func generateCards() {
        isWorking = true
        Task {
            let result = await AppleIntelligenceService.generateFlashcards(for: chapter, subjectName: subjectName, count: 5,
                focus: .keyConcepts, notesText: context, preferredTopics: [node.title])
            cards = result.cards
            store.appendGeneratedFlashcards(cards, sourceDocumentID: sourceNote?.id)
            isWorking = false; showCards = !cards.isEmpty
        }
    }

    private func generateQuiz() {
        guard let sourceNote else { answer = UploadedStudyContent.importMessage; return }
        quizzes = UploadedStudyContent.quiz(chapter: chapter, text: context, count: 5, topicQuery: node.title)
        for index in quizzes.indices { quizzes[index].sourceDocumentID = sourceNote.id }
        if quizzes.isEmpty { answer = UploadedStudyError.insufficientContent.localizedDescription }
        showQuiz = !quizzes.isEmpty

    }
}

struct MindMapSourceNotesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let references: [MindMapSource]
    let sourceNote: StudyNoteDocument?
    @State private var showPDF = false

    private var pdfURL: URL? {
        guard let url = MaterialImportService.localFileURL(for: sourceNote?.localFileName), url.pathExtension.lowercased() == "pdf" else { return nil }
        return url
    }

    var body: some View {
        NavigationStack {
            Group {
                if showPDF, let pdfURL {
                    DocumentPDFPreviewView(url: pdfURL)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(title).font(.system(size: 23, weight: .bold))
                            ForEach(Array(references.enumerated()), id: \.offset) { _, source in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text((source.page.map { "Page \($0) · " } ?? "") + source.section).font(.headline)
                                    Text(source.excerpt.isEmpty ? "Source heading" : source.excerpt).font(.system(size: 14))
                                }
                            }
                            if let sourceNote {
                                Divider()
                                Text("Complete source notes").font(.headline)
                                Text(sourceNote.extractedText).font(.system(size: 14))
                            } else if references.isEmpty {
                                Text("This saved map has no source references. Regenerate it from your notes to add them.")
                            }
                        }.padding(28).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    }
                }
            }
            .background(Color.appBackground)
            .navigationTitle("Source notes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if pdfURL != nil { ToolbarItem(placement: .primaryAction) { Button(showPDF ? "Notes" : "Original PDF") { showPDF.toggle() } } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct MindMapNodeEditor: View {
    @Environment(\.dismiss) private var dismiss
    let node: MindMapNode?
    let parentTitle: String
    var onSave: (String, String) -> Void
    @State private var title = ""
    @State private var summary = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(node == nil ? "Add under \(parentTitle)" : "Concept") { TextField("Concept title", text: $title) }
                Section("Explanation") { TextEditor(text: $summary).frame(minHeight: 120) }
            }
            .navigationTitle(node == nil ? "Add concept" : "Edit concept").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(title.trimmingCharacters(in: .whitespacesAndNewlines), summary); dismiss() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear { title = node?.title ?? ""; summary = node?.summary ?? "" }
        .presentationDetents([.medium, .large])
    }
}
