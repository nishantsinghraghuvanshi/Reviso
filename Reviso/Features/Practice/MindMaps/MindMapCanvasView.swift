import SwiftUI
import UIKit

enum MindMapViewportAction {
    case fit, reset, zoomIn, zoomOut, focus(UUID), navigate(CGPoint)
}

struct MindMapViewportRequest {
    var id = UUID()
    var action: MindMapViewportAction = .fit
}

/// Native scroll/zoom gestures are shared by Preview and Explore, with independent viewports.
struct MindMapCanvasView: UIViewRepresentable {
    let layout: MindMapLayout
    let selectedID: UUID?
    let expanded: Set<UUID>
    let showAll: Bool
    let request: MindMapViewportRequest
    @Binding var visibleRect: CGRect
    @Binding var zoom: CGFloat
    var onSelect: (UUID) -> Void
    var onToggle: (UUID) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MapScrollView {
        let scroll = MapScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 0.02
        scroll.maximumZoomScale = 3
        scroll.bouncesZoom = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .clear
        scroll.accessibilityIdentifier = "mind-map-canvas"
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear
        scroll.addSubview(host.view)
        context.coordinator.host = host
        context.coordinator.scroll = scroll
        scroll.onBoundsChange = { [weak coordinator = context.coordinator] in coordinator?.fit(animated: false) }
        return scroll
    }

    private var content: MindMapCanvasContent {
        MindMapCanvasContent(layout: layout, selectedID: selectedID, expanded: expanded, showAll: showAll,
                             onSelect: onSelect, onToggle: onToggle)
    }

    func updateUIView(_ scroll: MapScrollView, context: Context) {
        let coordinator = context.coordinator
        let changed = coordinator.fingerprint != layout.fingerprint
        let previousCenter = selectedID.flatMap { id in coordinator.previousLayout?.nodes.first(where: { $0.id == id })?.frame }
            .map { CGPoint(x: $0.midX * scroll.zoomScale - scroll.contentOffset.x,
                           y: $0.midY * scroll.zoomScale - scroll.contentOffset.y) }
        coordinator.parent = self
        coordinator.host?.rootView = content
        if changed {
            let oldScale = scroll.zoomScale
            scroll.setZoomScale(1, animated: false)
            coordinator.host?.view.frame = CGRect(origin: .zero, size: layout.size)
            scroll.contentSize = layout.size
            scroll.setZoomScale(oldScale, animated: false)
            coordinator.fingerprint = layout.fingerprint
            if coordinator.previousLayout == nil || showAll {
                DispatchQueue.main.async { coordinator.fit(animated: false) }
            } else if let selectedID, let previousCenter {
                DispatchQueue.main.async { coordinator.keepAnchor(selectedID, at: previousCenter) }
            }
            coordinator.previousLayout = layout
            if let pending = coordinator.pendingFocus, layout.nodes.contains(where: { $0.id == pending }) {
                DispatchQueue.main.async { coordinator.focus(pending, animated: true) }
            }
        }
        if coordinator.lastRequest != request.id {
            coordinator.lastRequest = request.id
            DispatchQueue.main.async { coordinator.perform(self.request.action) }
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: MindMapCanvasView
        weak var scroll: MapScrollView?
        var host: UIHostingController<MindMapCanvasContent>?
        var fingerprint: Int?
        var previousLayout: MindMapLayout?
        var lastRequest: UUID?
        var pendingFocus: UUID?
        init(_ parent: MindMapCanvasView) { self.parent = parent }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { host?.view }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { center(); publish() }
        func scrollViewDidScroll(_ scrollView: UIScrollView) { publish() }

        func fit(animated: Bool, readable: Bool = true) {
            guard let scroll, scroll.bounds.width > 0, scroll.bounds.height > 0 else { return }
            let fullScale = parent.layout.fitScale(in: scroll.bounds.size)
            let scale = !parent.showAll && readable ? max(0.85, fullScale) : fullScale
            scroll.minimumZoomScale = min(0.1, fullScale)
            scroll.setZoomScale(scale, animated: animated)
            center()
            let inset = scroll.contentInset
            scroll.setContentOffset(CGPoint(x: -inset.left, y: -inset.top), animated: animated)
            if scale > fullScale, let root = parent.layout.nodes.first(where: { $0.depth == 0 }) {
                focus(root.id, animated: false)
            }
            publish()
        }

        func center() {
            guard let scroll else { return }
            let horizontal = max(0, (scroll.bounds.width - scroll.contentSize.width) / 2)
            let vertical = max(0, (scroll.bounds.height - scroll.contentSize.height) / 2)
            let insets = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
            if scroll.contentInset != insets { scroll.contentInset = insets }
        }

        func focus(_ id: UUID, animated: Bool) {
            guard let frame = parent.layout.nodes.first(where: { $0.id == id })?.frame, let scroll else {
                pendingFocus = id
                return
            }
            pendingFocus = nil
            let scale = scroll.zoomScale
            let target = CGPoint(x: frame.midX * scale - scroll.bounds.width / 2, y: frame.midY * scale - scroll.bounds.height / 2)
            scroll.setContentOffset(clamped(target, in: scroll), animated: animated)
        }

        func keepAnchor(_ id: UUID, at screenPoint: CGPoint) {
            guard let frame = parent.layout.nodes.first(where: { $0.id == id })?.frame, let scroll else { return }
            let target = CGPoint(x: frame.midX * scroll.zoomScale - screenPoint.x,
                                 y: frame.midY * scroll.zoomScale - screenPoint.y)
            scroll.setContentOffset(clamped(target, in: scroll), animated: true)
        }

        private func clamped(_ point: CGPoint, in scroll: UIScrollView) -> CGPoint {
            CGPoint(x: max(-scroll.contentInset.left, min(point.x, scroll.contentSize.width - scroll.bounds.width + scroll.contentInset.right)),
                    y: max(-scroll.contentInset.top, min(point.y, scroll.contentSize.height - scroll.bounds.height + scroll.contentInset.bottom)))
        }

        func perform(_ action: MindMapViewportAction) {
            guard let scroll else { return }
            switch action {
            case .fit:
                pendingFocus = nil
                fit(animated: true, readable: false)
            case .reset:
                pendingFocus = nil
                fit(animated: true)
            case .zoomIn, .zoomOut:
                let multiplier: CGFloat
                if case .zoomIn = action { multiplier = 1.3 } else { multiplier = 1 / 1.3 }
                let scale = max(scroll.minimumZoomScale, min(scroll.maximumZoomScale, scroll.zoomScale * multiplier))
                let width = scroll.bounds.width / scale, height = scroll.bounds.height / scale
                let x = (scroll.contentOffset.x + scroll.bounds.width / 2) / scroll.zoomScale - width / 2
                let y = (scroll.contentOffset.y + scroll.bounds.height / 2) / scroll.zoomScale - height / 2
                scroll.zoom(to: CGRect(x: x, y: y, width: width, height: height), animated: true)
            case .focus(let id): focus(id, animated: true)
            case .navigate(let point):
                let offset = CGPoint(x: point.x * scroll.contentSize.width - scroll.bounds.width / 2,
                                     y: point.y * scroll.contentSize.height - scroll.bounds.height / 2)
                scroll.setContentOffset(clamped(offset, in: scroll), animated: true)
            }
        }

        private func publish() {
            guard let scroll, scroll.zoomScale > 0 else { return }
            let scale = scroll.zoomScale
            let rect = CGRect(x: scroll.contentOffset.x / scale, y: scroll.contentOffset.y / scale,
                              width: scroll.bounds.width / scale, height: scroll.bounds.height / scale)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.parent.visibleRect != rect { self.parent.visibleRect = rect }
                if abs(self.parent.zoom - scale) > 0.001 { self.parent.zoom = scale }
            }
        }
    }
}

final class MapScrollView: UIScrollView {
    var onBoundsChange: (() -> Void)?
    private var lastSize = CGSize.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastSize, bounds.width > 0, bounds.height > 0 {
            lastSize = bounds.size
            onBoundsChange?()
        }
    }
}

struct MindMapCanvasContent: View {
    let layout: MindMapLayout
    let selectedID: UUID?
    let expanded: Set<UUID>
    let showAll: Bool
    var onSelect: (UUID) -> Void
    var onToggle: (UUID) -> Void

    static func color(_ group: Int) -> Color {
        let palette: [Color] = [Color.appPrimary, Color("AppMap2"), Color("AppMap3"), Color("AppMap4"), Color("AppMap5"), Color("AppMap6")]
        return palette[max(0, group) % palette.count]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                let byID = Dictionary(uniqueKeysWithValues: layout.nodes.map { ($0.id, $0) })
                for placed in layout.nodes {
                    guard let id = placed.parentID, let parent = byID[id] else { continue }
                    let start = CGPoint(x: placed.side > 0 ? parent.frame.maxX : parent.frame.minX, y: parent.frame.midY)
                    let end = CGPoint(x: placed.side > 0 ? placed.frame.minX : placed.frame.maxX, y: placed.frame.midY)
                    let mid = (start.x + end.x) / 2
                    var path = Path()
                    path.move(to: start)
                    path.addCurve(to: end, control1: CGPoint(x: mid, y: start.y), control2: CGPoint(x: mid, y: end.y))
                    context.stroke(path, with: .color(Self.color(placed.group).opacity(placed.depth == 1 ? 0.65 : 0.4)),
                                   style: StrokeStyle(lineWidth: placed.depth == 1 ? 2.5 : 1.5, lineCap: .round))
                }
            }
            .allowsHitTesting(false)
            ForEach(layout.nodes) { placed in
                nodeView(placed)
                    .frame(width: placed.frame.width, height: placed.frame.height)
                    .position(x: placed.frame.midX, y: placed.frame.midY)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .animation(.easeInOut(duration: 0.28), value: layout.fingerprint)
    }

    private func nodeView(_ placed: MindMapPlacedNode) -> some View {
        let node = placed.node
        let isRoot = placed.depth == 0
        let color = isRoot ? Color.appPrimaryDeep : Self.color(placed.group)
        return VStack(spacing: 5) {
            Button { onSelect(node.id) } label: {
                Text(node.title)
                    .font(.system(size: isRoot ? 19 : (placed.depth == 1 ? 16 : 14), weight: placed.depth < 2 ? .bold : .semibold))
                    .foregroundStyle(isRoot ? .white : Color.appHeading)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(node.title), concept details")
            .accessibilityIdentifier("mind-map-node-\(node.title)")
            if !node.children.isEmpty {
                Button { if !showAll { onToggle(node.id) } else { onSelect(node.id) } } label: {
                    HStack(spacing: 4) {
                        if !showAll && !isRoot { Image(systemName: expanded.contains(node.id) ? "minus.circle.fill" : "plus.circle.fill") }
                        Text("\(node.children.count) \(node.children.count == 1 ? "concept" : "concepts")")
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isRoot ? Color.white.opacity(0.85) : color)
                    .frame(maxWidth: .infinity, minHeight: 18)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showAll || isRoot ? "\(node.title), \(node.children.count) concepts" : "\(expanded.contains(node.id) ? "Collapse" : "Expand") \(node.title)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: isRoot ? 23 : 17).fill(isRoot ? color : color.opacity(placed.depth == 1 ? 0.1 : 0.045)))
        .overlay(RoundedRectangle(cornerRadius: isRoot ? 23 : 17).stroke(selectedID == node.id ? Color.appPrimaryDeep : color.opacity(0.4), lineWidth: selectedID == node.id ? 2.5 : 1))
        .shadow(color: color.opacity(isRoot ? 0.14 : 0.04), radius: 6, y: 3)
    }
}

struct MindMapMinimap: View {
    let layout: MindMapLayout
    let visibleRect: CGRect
    var navigate: (CGPoint) -> Void

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / layout.size.width, proxy.size.height / layout.size.height)
            let origin = CGPoint(x: (proxy.size.width - layout.size.width * scale) / 2, y: (proxy.size.height - layout.size.height * scale) / 2)
            Canvas { context, _ in
                for placed in layout.nodes {
                    let rect = CGRect(x: origin.x + placed.frame.minX * scale, y: origin.y + placed.frame.minY * scale,
                                      width: max(2, placed.frame.width * scale), height: max(2, placed.frame.height * scale))
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(MindMapCanvasContent.color(placed.group).opacity(0.65)))
                }
                let intersection = visibleRect.intersection(CGRect(origin: .zero, size: layout.size))
                if !intersection.isNull {
                    let viewport = CGRect(x: origin.x + intersection.minX * scale, y: origin.y + intersection.minY * scale,
                                          width: intersection.width * scale, height: intersection.height * scale)
                    context.stroke(Path(roundedRect: viewport, cornerRadius: 3), with: .color(Color.appPrimaryDeep), lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                navigate(CGPoint(x: min(1, max(0, (value.location.x - origin.x) / (layout.size.width * scale))),
                                 y: min(1, max(0, (value.location.y - origin.y) / (layout.size.height * scale)))))
            })
        }
        .padding(10)
        .frame(width: 180, height: 112)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.appBorder))
        .accessibilityLabel("Map overview navigator. Drag to move around the map.")
    }
}
