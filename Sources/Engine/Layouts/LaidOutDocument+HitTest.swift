import Foundation

// MARK: - Hit testing

extension LaidOutDocument {
    func hitTest(_ id: LayoutID, x: CGFloat, y: CGFloat) -> LayoutHit? {
        var first: LayoutHit?
        visitHits(from: id, at: Point(x: x, y: y), { (hit: LayoutHit) -> Bool in
            first = hit
            return false
        })
        return first
    }

    func hits(_ id: LayoutID, x: CGFloat, y: CGFloat) -> [LayoutHit] {
        var all: [LayoutHit] = []
        visitHits(from: id, at: Point(x: x, y: y), { (hit: LayoutHit) -> Bool in
            all.append(hit)
            return true
        })
        return all
    }

    func canBeHit(_ node: NodeID) -> Bool {
        return tree.inputs.style(node).text.isVisible && PointerEvents.used(by: node, in: dom) == .auto
    }

    func linkHref(_ id: LayoutID, x: CGFloat, y: CGFloat) -> String? {
        let inputs: LayoutInputs = tree.inputs
        var current: NodeID? = hitTest(id, x: x, y: y)?.dom
        while let node = current {
            if inputs.tag(node) == "a", let href = inputs.attributes(node)["href"] {
                return href
            }
            current = inputs.parent(node)
        }
        return nil
    }

    private func visitHits(from root: LayoutID, at start: Point, _ goesOn: (LayoutHit) -> Bool) {
        CommittedGeometry.read({ visitBoxes(from: root, at: start, goesOn) })
    }

    private func visitBoxes(from root: LayoutID, at start: Point, _ goesOn: (LayoutHit) -> Bool) {
        var pending: [HitStep] = [.enter(root, start)]
        while let step: HitStep = pending.popLast() {
            switch step {
            case .enter(let id, let outside):
                let point: Point = pointInside(id, outside)
                let box: OpenHitBox = OpenHitBox(id: id, point: point, inlineBoxes: tree.isLine(id) ? tree.currentInlineBoxes(id) : nil)
                let children: [LayoutID] = hitChildren(of: box)
                guard !children.isEmpty, let childPoint: Point = pointForChildren(of: id, point) else {
                    if !visitOwnBox(box, goesOn) { return }
                    continue
                }
                pending.append(.leave(box))
                for child in tree.paintOrder(children) {
                    pending.append(.enter(child, childPoint))
                }
            case .leave(let box):
                if !visitOwnBox(box, goesOn) { return }
            }
        }
    }

    private func pointInside(_ id: LayoutID, _ point: Point) -> Point {
        guard let t: Point = tree.translation(of: id) else { return point }
        return Point(x: point.x - t.x, y: point.y - t.y)
    }

    private func pointForChildren(of id: LayoutID, _ point: Point) -> Point? {
        let scrollsContent: Bool = tree.isBlock(id)
            && tree.domView(id).element != nil
            && tree.domView(id).style.computed.layout.overflow == .scroll
        guard scrollsContent else { return point }
        guard tree.selfRect(id).containsPoint(point.x, point.y) else { return nil }
        return Point(x: point.x, y: point.y + scrollOffset(id))
    }

    private func hitChildren(of box: OpenHitBox) -> [LayoutID] {
        let children: [LayoutID] = tree.orderedChildren(of: box.id)
        return box.inlineBoxes == nil ? children : children.filter({ !tree.isText($0) })
    }

    private func visitOwnBox(_ open: OpenHitBox, _ goesOn: (LayoutHit) -> Bool) -> Bool {
        let id: LayoutID = open.id
        let x: CGFloat = open.point.x
        let y: CGFloat = open.point.y
        if let boxes: [InlineBox] = open.inlineBoxes {
            for box in boxes.reversed() {
                let rect: Rect = Rect(
                    left: box.geometry.x,
                    top: tree.y(id) + box.geometry.y,
                    right: box.geometry.x + box.geometry.width,
                    bottom: tree.y(id) + box.geometry.y + box.text.font.linespace
                )
                if rect.containsPoint(x, y), canBeHit(box.dom), !goesOn(LayoutHit(layout: id, dom: box.dom)) { return false }
            }
        }

        if tree.isLine(id) {
            for fragment in tree[line: id].inlineBoxes.fragments {
                let rect: Rect = fragment.rect.translated(dx: tree.x(id), dy: tree.y(id))
                if rect.containsPoint(x, y), canBeHit(fragment.dom), !goesOn(LayoutHit(layout: id, dom: fragment.dom)) { return false }
            }
        }

        let owner: NodeID = boxOwner(of: id)
        return !tree.selfRect(id).containsPoint(x, y) || !canBeHit(owner) || goesOn(LayoutHit(layout: id, dom: owner))
    }

    // CSS 2.1 §9.2.1.1: an anonymous block takes its properties from the block around it. Saka also
    // reports that block when the mouse hits the anonymous one, or a line in it, beside its contents.
    private func boxOwner(of id: LayoutID) -> NodeID {
        var box: LayoutID = id
        while tree.isLine(box) || tree.isAnonymousBox(box), let parent: LayoutID = tree.parentID(of: box) {
            box = parent
        }
        return tree.domID(of: box)
    }
}
