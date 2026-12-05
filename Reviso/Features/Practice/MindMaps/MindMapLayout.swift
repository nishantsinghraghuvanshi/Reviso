import UIKit

struct MindMapPlacedNode: Identifiable {
    var node: MindMapNode
    var frame: CGRect
    var depth: Int
    var group: Int
    var parentID: UUID?
    var side: CGFloat
    var id: UUID { node.id }
}

struct MindMapLayout {
    var nodes: [MindMapPlacedNode]
    var size: CGSize
    var fingerprint: Int

    static func make(root: MindMapNode, expanded: Set<UUID>, showAll: Bool) -> MindMapLayout {
        let gap: CGFloat = 38
        let levelGap: CGFloat = 100
        func children(_ node: MindMapNode, depth: Int) -> [MindMapNode] {
            showAll || depth == 0 || expanded.contains(node.id) ? node.children : []
        }
        func dimensions(_ node: MindMapNode, depth: Int) -> CGSize {
            let font = UIFont.systemFont(ofSize: depth == 0 ? 19 : (depth == 1 ? 16 : 14), weight: depth < 2 ? .bold : .semibold)
            let maxWidth: CGFloat = depth == 0 ? 248 : (depth == 1 ? 218 : 198)
            let natural = (node.title as NSString).size(withAttributes: [.font: font]).width + 40
            let width = min(maxWidth, max(depth == 0 ? 190 : 148, natural))
            let text = (node.title as NSString).boundingRect(with: CGSize(width: width - 32, height: .greatestFiniteMagnitude),
                                                           options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
            // Include both button labels, their gap and padding, with room for SwiftUI text rounding.
            return CGSize(width: width, height: max(depth == 0 ? 88 : 76, ceil(text.height) + (node.children.isEmpty ? 40 : 64)))
        }
        var heights: [UUID: CGFloat] = [:]
        func measure(_ node: MindMapNode, depth: Int) -> CGFloat {
            let descendants = children(node, depth: depth)
            let total = descendants.reduce(CGFloat.zero) { $0 + measure($1, depth: depth + 1) } + CGFloat(max(0, descendants.count - 1)) * gap
            let height = max(dimensions(node, depth: depth).height, total)
            heights[node.id] = height
            return height
        }
        _ = measure(root, depth: 0)
        var placements: [MindMapPlacedNode] = []
        let rootSize = dimensions(root, depth: 0)
        let rootRect = CGRect(x: -rootSize.width / 2, y: -rootSize.height / 2, width: rootSize.width, height: rootSize.height)
        placements.append(MindMapPlacedNode(node: root, frame: rootRect, depth: 0, group: -1, side: 0))
        func place(_ node: MindMapNode, parent: CGRect, y: CGFloat, side: CGFloat, depth: Int, group: Int, parentID: UUID) {
            let size = dimensions(node, depth: depth)
            let x = side > 0 ? parent.maxX + levelGap : parent.minX - levelGap - size.width
            let rect = CGRect(x: x, y: y - size.height / 2, width: size.width, height: size.height)
            placements.append(MindMapPlacedNode(node: node, frame: rect, depth: depth, group: group, parentID: parentID, side: side))
            let descendants = children(node, depth: depth)
            let total = descendants.reduce(CGFloat.zero) { $0 + (heights[$1.id] ?? 0) } + CGFloat(max(0, descendants.count - 1)) * gap
            var cursor = y - total / 2
            for child in descendants {
                let height = heights[child.id] ?? 0
                place(child, parent: rect, y: cursor + height / 2, side: side, depth: depth + 1, group: group, parentID: node.id)
                cursor += height + gap
            }
        }
        var left: [(Int, MindMapNode)] = [], right: [(Int, MindMapNode)] = []
        var leftHeight: CGFloat = 0, rightHeight: CGFloat = 0
        for (index, child) in root.children.enumerated() {
            // A branch stays on the same side as its visible subtree expands or collapses.
            let height = CGFloat(child.allNodes.count)
            if rightHeight <= leftHeight {
                right.append((index, child)); rightHeight += height + gap
            } else {
                left.append((index, child)); leftHeight += height + gap
            }
        }
        for (side, branches) in [(CGFloat(-1), left), (CGFloat(1), right)] {
            let height = branches.reduce(CGFloat.zero) { $0 + (heights[$1.1.id] ?? 0) } + CGFloat(max(0, branches.count - 1)) * gap
            var cursor = -height / 2
            for (group, child) in branches {
                let span = heights[child.id] ?? 0
                place(child, parent: rootRect, y: cursor + span / 2, side: side, depth: 1, group: group, parentID: root.id)
                cursor += span + gap
            }
        }
        let bounds = placements.reduce(rootRect) { $0.union($1.frame) }.insetBy(dx: -64, dy: -64)
        for index in placements.indices {
            placements[index].frame = placements[index].frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        }
        var hash = Hasher()
        hash.combine(root)
        hash.combine(expanded)
        hash.combine(showAll)
        return MindMapLayout(nodes: placements, size: bounds.size, fingerprint: hash.finalize())
    }

    func fitScale(in viewport: CGSize) -> CGFloat {
        guard viewport.width > 0, viewport.height > 0 else { return 1 }
        return min(1, min(viewport.width / max(1, size.width), viewport.height / max(1, size.height)))
    }
}
