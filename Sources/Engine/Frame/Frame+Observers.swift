import Foundation

// MARK: - Sizes for observers

extension Frame {
    // Resize Observer 1 §3.4.8: the border box, the content box, the padding before it, and §3.4.7 the depth.
    func observedSizes(of node: NodeID) -> [CGFloat] {
        let depth: CGFloat = CGFloat(sequence(first: dom.ref(node), next: { $0.flatParent }).reduce(0, { (count: Int, _: DOMRef) -> Int in count + 1 }))
        let boxes: [CGFloat] = boxSizes(of: node)
        guard let tree: LayoutTree = document, dom.isConnected(node), let id: LayoutID = tree.primaryLayout(for: node), !tree.isText(id) else {
            return [boxes[0], boxes[1], 0, 0, 0, 0, depth]
        }
        guard tree.isBlock(id) else {
            let content: Rect = tree.contentRect(id)
            return [boxes[0], boxes[1], content.width, content.height, 0, 0, depth]
        }
        let border: EdgeInsets = tree.borderWidths(id)
        let top: CGFloat = tree.padding(id, .paddingTop)
        let left: CGFloat = tree.padding(id, .paddingLeft)
        let width: CGFloat = boxes[0] - border.horizontal - left - tree.padding(id, .paddingRight)
        let height: CGFloat = boxes[1] - border.top - border.bottom - top - tree.padding(id, .paddingBottom)
        return [boxes[0], boxes[1], max(0, width), max(0, height), top, left, depth]
    }
}

// MARK: - Intersections

extension Frame {
    enum IntersectionRoot {
        case window
        case document
        case element(NodeID)
    }

    // Intersection Observer §3.2.7: the target, what is seen of it and the root, 1 if they touch and 1 if
    // the root may be known. Percentages of the root margin at the top and bottom are of the height, as in other browsers.
    func intersection(of target: NodeID, with root: IntersectionRoot, margins: IntersectionMargins) -> [CGFloat] {
        let isKnown: Bool = tab.map({ $0.rootFrame.origin.isSameOrigin(as: origin) }) ?? true
        let bounds: Rect = rootRect(root, margins: margins, isKnown: isKnown)
        guard let shown: Rect = boundingRect(of: target) else { return Self.values(nil, nil, bounds, isKnown: isKnown) }
        var seen: Rect? = shown
        var offset: Point = Point(x: 0, y: 0)
        var frame: Frame = self
        var node: NodeID = target
        while seen != nil {
            guard let (clips, reached): ([Rect], Bool) = frame.clips(around: node, upTo: root, margins: margins) else { return Self.values(shown, nil, bounds, isKnown: isKnown) }
            for clip: Rect in clips { seen = seen?.touching(clip) }
            guard !reached, case .window = root, let parent: Frame = frame.parentFrame, let element: NodeID = frame.links.element else { break }
            seen = seen?.touching(frame.viewportRect)
            guard let origin: Point = parent.contentOrigin(of: element) else { return Self.values(shown, nil, bounds, isKnown: isKnown) }
            seen = seen?.translated(dx: origin.x, dy: origin.y)
            offset = Point(x: offset.x + origin.x, y: offset.y + origin.y)
            frame = parent
            node = element
        }
        seen = seen?.touching(bounds)?.translated(dx: -offset.x, dy: -offset.y)
        return Self.values(shown, seen, bounds, isKnown: isKnown)
    }

    private static func values(_ target: Rect?, _ seen: Rect?, _ root: Rect, isKnown: Bool) -> [CGFloat] {
        let rects: [CGFloat] = [target, seen, root].flatMap({ (rect: Rect?) -> [CGFloat] in rect.map({ [$0.left, $0.top, $0.width, $0.height] }) ?? [0, 0, 0, 0] })
        return rects + [seen == nil ? 0 : 1, isKnown ? 1 : 0]
    }

    private var viewportRect: Rect { Rect(left: 0, top: 0, right: frameWidth, bottom: frameHeight) }

    private func rootRect(_ root: IntersectionRoot, margins: IntersectionMargins, isKnown: Bool) -> Rect {
        switch root {
        case .window:
            let rect: Rect = (tab?.rootFrame ?? self).viewportRect
            return isKnown ? margins.root.grow(rect) : rect
        case .document:
            return margins.root.grow(viewportRect)
        case .element(let id):
            let rect: Rect = (clipsContent(id) ? paddingRect(of: id) : boundingRect(of: id)) ?? .zero
            return margins.root.grow(scrolls(id) ? margins.scroll.grow(rect) : rect)
        }
    }

    // What cuts the target, from inside out. Nothing at all when the root element does not hold it.
    // CSS 2.1 §11.1.1: overflow cuts only what has its containing block inside.
    private func clips(around target: NodeID, upTo root: IntersectionRoot, margins: IntersectionMargins) -> ([Rect], Bool)? {
        var clips: [Rect] = []
        var position: LayoutStyle.Position = dom.ref(target).style.computed.layout.position.kind
        var current: DOMRef? = dom.ref(target).flatParent
        while let node: DOMRef = current {
            let own: LayoutStyle.Position = node.style.computed.layout.position.kind
            if case .element(let id) = root, id == node.id { return position == .fixed ? nil : (clips, true) }
            let holds: Bool = position != .fixed && (position != .absolute || own != .staticFlow)
            if holds {
                position = own
                if node.id != dom.root, node.element?.tag != "body", clipsContent(node.id), let rect: Rect = paddingRect(of: node.id) {
                    clips.append(scrolls(node.id) ? margins.scroll.grow(rect) : rect)
                }
            }
            current = node.flatParent
        }
        if case .element = root { return nil }
        return (clips, false)
    }

    private func clipsContent(_ node: NodeID) -> Bool {
        return dom.ref(node).style.computed.layout.overflow != .visible
    }

    private func scrolls(_ node: NodeID) -> Bool {
        return [.scroll, .auto, .hidden].contains(dom.ref(node).style.computed.layout.overflow)
    }

    private func paddingRect(of node: NodeID) -> Rect? {
        guard let rect: Rect = boundingRect(of: node), let tree: LayoutTree = document, let id: LayoutID = tree.primaryLayout(for: node), !tree.isText(id) else { return nil }
        let border: EdgeInsets = tree.borderWidths(id)
        return Rect(left: rect.left + border.left, top: rect.top + border.top, right: rect.right - border.right, bottom: rect.bottom - border.bottom)
    }

    private func contentOrigin(of iframe: NodeID) -> Point? {
        guard let rect: Rect = boundingRect(of: iframe), let tree: LayoutTree = document, let id: LayoutID = tree.primaryLayout(for: iframe) else { return nil }
        let outer: Rect = tree.selfRect(id)
        return Point(x: rect.left + tree.x(id) - outer.left, y: rect.top + tree.y(id) - outer.top)
    }
}

// MARK: - Touching rectangles

private extension Rect {
    static let zero: Rect = Rect(left: 0, top: 0, right: 0, bottom: 0)

    // Intersection Observer §3.2.10: rectangles that only share an edge count too.
    func touching(_ other: Rect) -> Rect? {
        let shared: Rect = Rect(left: max(left, other.left), top: max(top, other.top), right: min(right, other.right), bottom: min(bottom, other.bottom))
        return shared.left <= shared.right && shared.top <= shared.bottom ? shared : nil
    }
}
