import SwiftUI

struct MindMapWorkspaceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(VoiceAssistantManager.self) private var voice

    @State var mindMap: MindMapDocument
    let subjectName: String
    let bookDiscipline: String
    let chapter: ChapterItem
    let skipReviewScreen: Bool

    @State private var isReviewingContent = true
    @State private var clock = SessionClock()
    @State private var initialized = false
    @State private var expanded: Set<UUID> = []
    @State private var selectedID: UUID?
    @State private var detailNode: MindMapNode?
    @State private var showPreview = false
    @State private var previewSelection: UUID?
    @State private var editorNode: MindMapNode?
    @State private var editorParentID: UUID?
    @State private var showEditor = false
    @State private var isRegenerating = false
    @State private var savedBanner = false
    @State private var generationError: String?
    @State private var request = MindMapViewportRequest()

    private var root: MindMapNode { mindMap.rootNode }
    private var sourceNote: StudyNoteDocument? {
        store.sourceNote(for: mindMap)
    }
    private var sourceText: String { sourceNote?.extractedText ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if sourceNote == nil {
                ContentUnavailableView("Import material first", systemImage: "doc.badge.plus", description: Text(UploadedStudyContent.importMessage))
            } else if isReviewingContent {
                reviewScreen
            } else {
                MindMapBoard(root: root, selectedID: $selectedID, expanded: $expanded, request: $request, showAll: false) { node in
                    detailNode = node
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 20)
        .background(Color.appBackground.ignoresSafeArea())
        .onAppear {
            guard !initialized else { return }
            initialized = true
            isReviewingContent = !skipReviewScreen
            if let sourceNote {
                let source = MindMapDocumentUnderstanding.read(sourceNote.extractedText, title: sourceNote.title, chapterTitle: chapter.title)
                mindMap.replaceRoot(IntelligentMindMapService.validate(mindMap.fullRootNode, source: source).root)
                mindMap.sourceDocumentID = sourceNote.id
            }
            expanded = Set(root.children.filter { !$0.children.isEmpty }.map(\.id))
            syncVoiceContext()
        }
        .alert("Study material needed", isPresented: Binding(get: { generationError != nil }, set: { if !$0 { generationError = nil } })) {
            Button("OK") { generationError = nil }
        } message: { Text(generationError ?? "") }
        .onChange(of: selectedID) { _, _ in clock.touch(); syncVoiceContext() }
        .onChange(of: isReviewingContent) { _, _ in syncVoiceContext() }
        .onChange(of: voice.latestCommand) { _, envelope in
            if let envelope { handleVoice(envelope.action) }
        }
        .fullScreenCover(isPresented: $showPreview, onDismiss: { restoreExploration() }) {
            MindMapPreviewScreen(map: mindMap, selectedID: $previewSelection, subjectName: subjectName, chapter: chapter, sourceNote: sourceNote)
                .environment(store).environment(voice)
        }
        .sheet(item: $detailNode) { node in
            MindMapNodeDetailSheet(node: node, map: mindMap, chapter: chapter, subjectName: subjectName, sourceNote: sourceNote) { updated in
                updateNode(updated)
            } onDelete: {
                var tree = mindMap.fullRootNode
                tree.remove(id: node.id)
                mindMap.replaceRoot(tree)
                selectedID = nil
                detailNode = nil
                savedBanner = false
            }
        }
        .sheet(isPresented: $showEditor) {
            MindMapNodeEditor(node: editorNode, parentTitle: editorParentID.flatMap { root.node(id: $0)?.title } ?? root.title) { title, summary in
                var tree = mindMap.fullRootNode
                let parent = editorParentID ?? tree.id
                let node = MindMapNode(title: title, summary: summary, confidence: 1, groupingRationale: "Added by the student.")
                tree.update(id: parent) { $0.children.append(node) }
                mindMap.replaceRoot(tree)
                expanded.insert(parent)
                selectedID = node.id
                savedBanner = false
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            RevisoBackButton(label: isReviewingContent || skipReviewScreen ? "Back to mind maps" : "Back to review") {
                if isReviewingContent || skipReviewScreen { dismiss() } else { isReviewingContent = true }
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(root.title).font(.system(size: 27, weight: .bold)).foregroundStyle(Color.appHeading)
                    Text(subjectName)
                        .font(.system(size: 12)).foregroundStyle(Color.appSecondaryText)
                }
                Spacer()
                Button {
                    previewSelection = selectedID
                    if sourceNote != nil { showPreview = true }
                } label: {
                    Label("Full map preview", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.appLabel(.bold))
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(Color.appPrimaryTint, in: Capsule())
                }
                .buttonStyle(.plain).foregroundStyle(Color.appPrimaryDeep)
                .accessibilityIdentifier("full-map-preview")
                Button { if sourceNote != nil { save() } } label: {
                    Text(savedBanner ? "Saved" : "Save map").font(.appLabel(.bold))
                        .padding(.horizontal, 18).frame(height: 42)
                        .foregroundStyle(.white).background(Color.appPrimaryDeep, in: Capsule())
                }.buttonStyle(.plain)
                Menu {
                    Button("Review content", systemImage: "doc.text.magnifyingglass") { isReviewingContent = true }
                    Button("Add concept", systemImage: "plus") {
                        editorNode = nil; editorParentID = selectedID; showEditor = true
                    }
                    Button("Regenerate from source", systemImage: "arrow.clockwise") { regenerate() }
                        .disabled(isRegenerating || sourceNote == nil)
                    Button("Collapse all", systemImage: "rectangle.compress.vertical") { expanded = []; request = .init(action: .fit) }
                    Button("Reset view", systemImage: "arrow.counterclockwise") { request = .init(action: .reset) }
                } label: {
                    Image(systemName: "ellipsis").font(.appHeading(.semibold)).frame(width: 40, height: 42)
                }.foregroundStyle(Color.appPrimaryDeep)
            }
            if isRegenerating {
                HStack { ProgressView(); Text("Understanding the source and refining concept groups…").font(.system(size: 13)) }
            }
            if let notes = mindMap.generationNotes, !notes.isEmpty {
                DisclosureGroup {
                    ForEach(notes, id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(Color.appSecondaryText) }
                } label: {
                    Label("About this map", systemImage: "info.circle").font(.appCaption(.medium))
                }.tint(Color.appPrimary)
            }
        }
    }

    private var reviewScreen: some View {
        GeometryReader { proxy in
            HStack(alignment: .top, spacing: 24) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Review source content").font(.system(size: 22, weight: .bold))
                        Text(mindMap.sourceDocumentName).font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                        Text(sourceText).font(.system(size: 14)).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
                }
                .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 16) {
                    Text("Major concepts").font(.appHeading(.bold))
                    Text("Choose the groups to explore. Supporting facts stay with their concepts.")
                        .font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                    ScrollView {
                        ForEach($mindMap.branches) { $branch in
                            Toggle(branch.title, isOn: $branch.isIncluded)
                                .font(.appBody(.semibold)).tint(Color.appPrimary)
                                .padding(.vertical, 8)
                        }
                    }
                    Button {
                        isReviewingContent = false
                    } label: {
                        Label("Explore mind map", systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.appBody(.bold)).frame(maxWidth: .infinity).frame(height: 46)
                            .foregroundStyle(.white).background(Color.appPrimaryDeep, in: Capsule())
                    }.buttonStyle(.plain).disabled(root.children.isEmpty)
                }
                .padding(24).frame(width: min(360, proxy.size.width * 0.36))
                .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22))
            }
        }
        .foregroundStyle(Color.appHeading)
    }

    private func updateNode(_ node: MindMapNode) {
        var tree = mindMap.fullRootNode
        tree.update(id: node.id) { $0 = node }
        mindMap.replaceRoot(tree)
        savedBanner = false
    }

    private func regenerate() {
        guard sourceNote != nil else { generationError = UploadedStudyContent.importMessage; return }
        isRegenerating = true
        let text = sourceText
        Task {
            defer { isRegenerating = false }
            do {
                let result = try await IntelligentMindMapService.generate(for: chapter, sourceTitle: mindMap.sourceDocumentName, text: text)
                mindMap.replaceRoot(result.map.fullRootNode)
                mindMap.title = result.map.title
                mindMap.generationNotes = result.map.generationNotes
                mindMap.generationVersion = result.map.generationVersion
                expanded = Set(root.children.map(\.id)); selectedID = nil; savedBanner = false
                request = .init(action: .fit)
                store.saveMindMap(mindMap)
            } catch { generationError = error.localizedDescription }
        }

    }

    private func save() {
        store.saveMindMap(mindMap)
        if !savedBanner {
            let subject = SubjectItem(id: chapter.subjectID, name: subjectName, subtitleSummary: "", iconAssetName: "SubjectBookIcon")
            store.recordPracticeCompletion(subject: subject, chapter: chapter, modeLabel: "Mind Map", recallScore: 85, minutesSpent: clock.minutes())
        }
        savedBanner = true
    }

    private func syncVoiceContext() {
        voice.screenContext = .mindMap(chapterTitle: chapter.title, isReviewing: isReviewingContent, hasFocusedBranch: selectedID != nil)
    }

    private func focus(_ node: MindMapNode) {
        isReviewingContent = false
        selectedID = node.id
        expanded.formUnion(root.path(to: node.id) ?? [node.id])
        request = .init(action: .focus(node.id))
        voice.speak(([node.title, node.summary] + node.children.map(\.title)).filter { !$0.isEmpty }.joined(separator: ". "))
    }

    private func restoreExploration() {
        if let previewSelection, previewSelection != selectedID, let path = root.path(to: previewSelection) {
            selectedID = previewSelection
            expanded.formUnion(path.dropLast())
            request = .init(action: .focus(previewSelection))
        }
        syncVoiceContext()
    }

    private func handleVoice(_ action: VoiceDispatchedAction) {
        switch action {
        case .buildMindMapFromReview: isReviewingContent = false
        case .readMindMapOverview: voice.speak(([root.title] + root.children.map(\.title)).joined(separator: ". "))
        case .focusMindMapBranch(let index, let query):
            if let index, root.children.indices.contains(index) { focus(root.children[index]) }
            else if let query, let found = root.allNodes.first(where: { $0.title.localizedCaseInsensitiveContains(query) }) { focus(found) }
        case .nextMindMapBranch:
            guard !root.children.isEmpty else { return }
            let index = root.children.firstIndex { $0.id == selectedID } ?? -1
            focus(root.children[(index + 1) % root.children.count])
        case .collapseMindMapBranch:
            if let selectedID { expanded.remove(selectedID) } else { expanded = [] }
            selectedID = nil; request = .init(action: .fit)
        case .addMindMapNode(let title):
            var tree = mindMap.fullRootNode
            let parent = selectedID ?? tree.id
            tree.update(id: parent) { $0.children.append(MindMapNode(title: title, groupingRationale: "Added by the student.")) }
            mindMap.replaceRoot(tree); expanded.insert(parent); store.saveMindMap(mindMap)
        case .saveMindMap: save()
        case .closeSession: dismiss()
        default: break
        }
    }
}

struct MindMapBoard: View {
    let root: MindMapNode
    @Binding var selectedID: UUID?
    @Binding var expanded: Set<UUID>
    @Binding var request: MindMapViewportRequest
    let showAll: Bool
    var showDetails: (MindMapNode) -> Void
    @State private var layout: MindMapLayout?
    @State private var visibleRect = CGRect.zero
    @State private var zoom: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            if let layout {
                ZStack(alignment: .topLeading) {
                    MindMapCanvasView(layout: layout, selectedID: selectedID, expanded: expanded, showAll: showAll,
                                      request: request, visibleRect: $visibleRect, zoom: $zoom) { id in
                        selectedID = id
                        if !showAll, id != root.id, let node = root.node(id: id), !node.children.isEmpty { toggle(id) }
                    } onToggle: { id in toggle(id) }
                    Text(showAll ? "Complete hierarchy · Pinch to zoom · Drag to pan" : "Tap concepts to explore · Pinch to zoom · Drag to pan")
                        .font(.system(size: 12)).foregroundStyle(Color.appSecondaryText)
                        .padding(18).allowsHitTesting(false)
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                control("minus", label: "Zoom out", action: .zoomOut)
                                Text("\(Int(zoom * 100))%").font(.system(size: 11, weight: .medium)).monospacedDigit().frame(width: 42)
                                control("plus", label: "Zoom in", action: .zoomIn)
                                Divider().frame(height: 20)
                                control("arrow.up.left.and.arrow.down.right", label: "Fit to screen", action: .fit)
                                control("arrow.counterclockwise", label: "Reset view", action: .reset)
                            }.padding(5).background(.regularMaterial, in: Capsule())
                        }
                        Spacer()
                        HStack(alignment: .bottom) {
                            if let selectedID, let node = root.node(id: selectedID) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(node.title).font(.system(size: 16, weight: .bold))
                                        Spacer()
                                        Button { self.selectedID = nil } label: { Image(systemName: "xmark.circle.fill") }
                                            .accessibilityLabel("Clear selected concept")
                                    }
                                    if !node.summary.isEmpty { Text(node.summary).font(.system(size: 12)).lineLimit(2) }
                                    Button("Concept details", systemImage: "info.circle") { showDetails(node) }
                                        .font(.appLabel(.bold))
                                        .accessibilityIdentifier("concept-details")
                                }
                                .foregroundStyle(Color.appHeading).padding(16).frame(maxWidth: 360, alignment: .leading)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                            }
                            Spacer()
                            if layout.nodes.count > 14, proxy.size.width >= 700 {
                                MindMapMinimap(layout: layout, visibleRect: visibleRect) { point in request = .init(action: .navigate(point)) }
                            }
                        }
                    }.padding(16)
                }
            }
        }
        .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.appBorder))
        .onAppear { rebuild() }
        .onChange(of: root) { _, _ in rebuild() }
        .onChange(of: expanded) { _, _ in rebuild() }
    }

    private func control(_ symbol: String, label: String, action: MindMapViewportAction) -> some View {
        Button { request = .init(action: action) } label: {
            Image(systemName: symbol).font(.appLabel(.semibold)).frame(width: 36, height: 34)
        }.buttonStyle(.plain).foregroundStyle(Color.appPrimaryDeep).accessibilityLabel(label)
    }

    private func toggle(_ id: UUID) {
        guard id != root.id else { return }
        selectedID = id
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    private func rebuild() { layout = MindMapLayout.make(root: root, expanded: expanded, showAll: showAll) }
}

struct MindMapPreviewScreen: View {
    @Environment(\.dismiss) private var dismiss
    let map: MindMapDocument
    @Binding var selectedID: UUID?
    let subjectName: String
    let chapter: ChapterItem
    let sourceNote: StudyNoteDocument?
    @State private var expanded: Set<UUID> = []
    @State private var request = MindMapViewportRequest()
    @State private var detailNode: MindMapNode?

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                RevisoBackButton(label: "Back to mind map") { dismiss() }
                Spacer()
            }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(map.rootConcept).font(.system(size: 27, weight: .bold))
                    Text("Full map preview · All \(map.fullRootNode.allNodes.count) concepts visible")
                        .font(.system(size: 13)).foregroundStyle(Color.appSecondaryText)
                }
                Spacer()
                Button("Return to Explore", systemImage: "point.3.connected.trianglepath.dotted") { dismiss() }
                    .font(.appBody(.bold)).padding(.horizontal, 18).frame(height: 44)
                    .foregroundStyle(Color.appPrimaryDeep).background(Color.appPrimaryTint, in: Capsule())
                    .accessibilityIdentifier("return-to-explore")
            }
            MindMapBoard(root: map.fullRootNode, selectedID: $selectedID, expanded: $expanded, request: $request, showAll: true) { detailNode = $0 }
        }
        .padding(24).foregroundStyle(Color.appHeading)
        .background(Color.appBackground.ignoresSafeArea())
        .sheet(item: $detailNode) { node in
            MindMapNodeDetailSheet(node: node, map: map, chapter: chapter, subjectName: subjectName, sourceNote: sourceNote)
        }
    }
}
