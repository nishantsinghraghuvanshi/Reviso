import Foundation

enum MindMapNodeKind: String, Codable, Sendable {
    case central, major, concept, subconcept
}

struct MindMapSource: Codable, Hashable, Sendable {
    var page: Int?
    var section: String
    var excerpt: String
}

struct MindMapRelationship: Codable, Hashable, Sendable {
    var targetID: UUID
    var label: String
    var evidence: String
}

struct MindMapNode: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var kind: MindMapNodeKind = .concept
    var summary = ""
    var keyPoints: [String] = []
    var definitions: [String] = []
    var examples: [String] = []
    var formulas: [String] = []
    var notes: [String] = []
    var sources: [MindMapSource] = []
    var importance: Double = 0.5
    var confidence: Double = 1
    var groupingRationale = ""
    var relationships: [MindMapRelationship] = []
    var children: [MindMapNode] = []

    var allNodes: [MindMapNode] { [self] + children.flatMap(\.allNodes) }
    var depth: Int { 1 + (children.map(\.depth).max() ?? 0) }

    func node(id: UUID) -> MindMapNode? {
        if self.id == id { return self }
        for child in children {
            if let found = child.node(id: id) { return found }
        }
        return nil
    }

    func path(to id: UUID) -> [UUID]? {
        if self.id == id { return [id] }
        for child in children {
            if let path = child.path(to: id) { return [self.id] + path }
        }
        return nil
    }

    mutating func update(id: UUID, _ change: (inout MindMapNode) -> Void) {
        if self.id == id { change(&self); return }
        for index in children.indices { children[index].update(id: id, change) }
    }

    mutating func remove(id: UUID) {
        children.removeAll { $0.id == id }
        for index in children.indices { children[index].remove(id: id) }
    }
}

extension MindMapDocument {
    /// Both legacy maps and new maps use the same renderer and retain their original IDs.
    var rootNode: MindMapNode {
        let included = Set(branches.filter(\.isIncluded).map(\.id))
        var tree = fullRootNode
        tree.children.removeAll { !included.contains($0.id) }
        return tree
    }

    var fullRootNode: MindMapNode {
        if let conceptTree { return conceptTree }
        return MindMapNode(id: id, title: rootConcept, kind: .central, children: branches.map { branch in
            MindMapNode(id: branch.id, title: branch.title, kind: .major, children: branch.subtopics.map {
                MindMapNode(id: $0.id, title: $0.title, summary: $0.detail)
            })
        })
    }

    mutating func replaceRoot(_ root: MindMapNode) {
        let excluded = Set(branches.filter { !$0.isIncluded }.map(\.id))
        conceptTree = root
        rootConcept = root.title
        // Preserve the projection used by Library counts, review controls and voice navigation.
        branches = root.children.map { child in
            MindMapBranch(id: child.id, title: child.title, isIncluded: !excluded.contains(child.id), subtopics: child.children.map {
                MindMapSubtopic(id: $0.id, title: $0.title, detail: $0.summary)
            })
        }
    }
}
