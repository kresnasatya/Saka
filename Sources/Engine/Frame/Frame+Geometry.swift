import Foundation

// MARK: - Frame geometry

extension Frame {
    // CSSOM View §4: in CSS pixels, with the scrollbar.
    var windowSize: Size {
        parentFrame?.settleLayout()
        return Size(width: frameWidth, height: frameHeight)
    }

    // HTML §8.1.3.5 "secure contexts": the page at the top decides for all its frames.
    var isSecureContext: Bool {
        return (tab?.rootFrame.url ?? url)?.isTrustworthy ?? false
    }

    // CSSOM View §4
    var devicePixelRatio: Double {
        guard let browser: Browser = tab?.browser else { return 1 }
        return Double(ContentScale(display: browser.display.scale, page: pageZoom).effective)
    }

    // CSSOM View §2.3: the screen area, then the available screen area.
    var screenSizes: [CGFloat] {
        let display: DisplayInfo = tab?.browser?.display ?? DisplayInfo()
        return [display.size.width, display.size.height, display.availableSize.width, display.availableSize.height]
    }

    // CSSOM View §6 and §7: the border box, the padding box, and the borders before it. An inline box has no padding box.
    func boxSizes(of node: NodeID) -> [CGFloat] {
        guard let outer: Rect = boundingRect(of: node), let tree: LayoutTree = document else { return [0, 0, 0, 0, 0, 0] }
        let size: Size = Size(width: outer.right - outer.left, height: outer.bottom - outer.top)
        if node == dom.root { return [size.width, size.height, windowSize.width, windowSize.height, 0, 0] }
        guard let id: LayoutID = tree.primaryLayout(for: node), !tree.isText(id) else { return [size.width, size.height, 0, 0, 0, 0] }
        let border: EdgeInsets = tree.borderWidths(id)
        return [size.width, size.height, size.width - border.left - border.right, size.height - border.top - border.bottom, border.left, border.top]
    }

    func contentSize(of node: NodeID) -> Size? {
        guard let outer: Rect = boundingRect(of: node), document?.primaryLayout(for: node) != nil else { return nil }
        let edges: EdgeInsets = dom.ref(node).style.computed.box.paddingAndBorder
        return Size(width: outer.right - outer.left - edges.horizontal, height: outer.bottom - outer.top - edges.vertical)
    }

    // CSSOM View §5 "elementFromPoint()": nothing outside the viewport, and the root element where no other is hit.
    func element(at point: Point) -> NodeID? {
        guard let shown: LaidOutDocument = laidOut(shownAt: point) else { return nil }
        guard let hit: LayoutHit = shown.hitTest(shown.tree.rootID, x: point.x, y: point.y + scroll) else { return dom.root }
        return element(of: hit)
    }

    // CSSOM View §5 "elementsFromPoint()": every box counts, as if nothing were on top of it.
    func elements(at point: Point) -> [NodeID] {
        guard let shown: LaidOutDocument = laidOut(shownAt: point) else { return [] }
        var found: [NodeID] = []
        for hit: LayoutHit in shown.hits(shown.tree.rootID, x: point.x, y: point.y + scroll) {
            guard let element: NodeID = element(of: hit) else { continue }
            for id: NodeID in [element] + inlineBoxes(around: element, at: point, in: shown) where !found.contains(id) { found.append(id) }
        }
        return found.contains(dom.root) ? found : found + [dom.root]
    }

    private func laidOut(shownAt point: Point) -> LaidOutDocument? {
        let size: Size = windowSize
        settleLayout()
        guard point.x >= 0, point.y >= 0, point.x <= size.width, point.y <= size.height else { return nil }
        return laidOut
    }

    private func element(of hit: LayoutHit) -> NodeID? {
        return dom.isElement(hit.dom) ? hit.dom : dom.flatParent(of: hit.dom)
    }

    private func inlineBoxes(around element: NodeID, at point: Point, in shown: LaidOutDocument) -> [NodeID] {
        guard shown.tree.primaryLayout(for: element) == nil else { return [] }
        var boxes: [NodeID] = []
        var current: NodeID? = dom.flatParent(of: element)
        while let id: NodeID = current, shown.tree.primaryLayout(for: id) == nil {
            if shown.canBeHit(id), clientRects(of: id).contains(where: { $0.containsPoint(point.x, point.y) }) { boxes.append(id) }
            current = dom.flatParent(of: id)
        }
        return boxes
    }

    // CSSOM View §6 "getBoundingClientRect()": all rectangles without an area are left out, if there are others.
    func boundingRect(of node: NodeID) -> Rect? {
        let rects: [Rect] = shownRects(of: node).flatMap({ $0 })
        let sized: [Rect] = rects.filter({ $0.right > $0.left && $0.bottom > $0.top })
        guard let first: Rect = sized.first ?? rects.first else { return nil }
        return sized.dropFirst().reduce(first, { $0.union($1) })
    }

    // CSSOM View §6 "getClientRects()"
    func clientRects(of node: NodeID) -> [Rect] {
        return shownRects(of: node).compactMap({ (rects: [Rect]) -> Rect? in
            rects.first.map({ (first: Rect) -> Rect in rects.dropFirst().reduce(first, { $0.union($1) }) })
        })
    }

    private func shownRects(of node: NodeID) -> [[Rect]] {
        guard dom.isConnected(node) else { return [] }
        settleLayout()
        guard let laidOut: LaidOutDocument else { return [] }
        let offset: Point = laidOut.shownOffset(of: dom.ref(node))
        return laidOut.tree.boxRects(of: dom.ref(node)).map({ (rects: [Rect]) -> [Rect] in rects.map({ $0.translated(dx: offset.x, dy: offset.y - scroll) }) })
    }
}

// MARK: - LayoutTree geometry

@MainActor
private extension LayoutTree {
    func boxRects(of node: DOMRef) -> [[Rect]] {
        guard let id: LayoutID = primaryLayout(for: node.id), !isText(id) else { return inlineRects(of: node) }
        guard case .document = kind(id) else { return [[selfRect(id)]] }
        return childrenIDs(of: id).first.map({ [[selfRect($0)]] }) ?? []
    }

    func inlineRects(of node: DOMRef) -> [[Rect]] {
        guard let block: LayoutID = LayoutInvalidation.nearestBlock(node)?.id else { return [] }
        let inside: Set<NodeID> = Set(flatTreeToList(node).map({ $0.id }))
        return treeToList(self, block).map({ (id: LayoutID) -> [Rect] in
            guard isLine(id) else { return inside.contains(domID(of: id)) && !isText(id) ? [selfRect(id)] : [] }
            return textRects(in: id, of: inside)
                + self[line: id].inlineBoxes.fragments
                .filter({ inside.contains($0.dom) })
                .map({ $0.rect.translated(dx: x(id), dy: y(id)) })
        })
    }

    private func textRects(in line: LayoutID, of nodes: Set<NodeID>) -> [Rect] {
        guard let boxes: [InlineBox] = currentInlineBoxes(line) else {
            return childrenIDs(of: line)
                .enumerated()
                .filter({ isText($0.element) && nodes.contains(domID(of: $0.element)) })
                .map({ withoutTrailingSpace(selfRect($0.element), spaceAfter(childAt: $0.offset, in: line)) })
        }
        return boxes.enumerated().filter({ nodes.contains($0.element.dom) }).map({ (index: Int, box: InlineBox) -> Rect in
            let top: CGFloat = y(line) + box.geometry.y
            let rect: Rect = Rect(
                left: box.geometry.x,
                top: top,
                right: box.geometry.x + box.geometry.width,
                bottom: top + box.text.font.linespace
            )
            return withoutTrailingSpace(rect, spaceAfter(childAt: index, in: line))
        })
    }

    private func withoutTrailingSpace(_ rect: Rect, _ space: CGFloat) -> Rect {
        return Rect(left: rect.left, top: rect.top, right: max(rect.left, rect.right - space), bottom: rect.bottom)
    }
}

extension LaidOutDocument {
    func shownOffset(of node: DOMRef) -> Point {
        var offset: Point = Point(x: 0, y: 0)
        var current: DOMRef? = node
        while let step: DOMRef = current {
            if let translation: Point = step.style.computed.visual.effects.translation {
                offset = Point(x: offset.x + translation.x, y: offset.y + translation.y)
            }
            if step.id != node.id, let id: LayoutID = tree.primaryLayout(for: step.id), tree.isBlock(id) {
                offset = Point(x: offset.x, y: offset.y - scrollOffset(id))
            }
            current = step.flatParent
        }
        return offset
    }
}
