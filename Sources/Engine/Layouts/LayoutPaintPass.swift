import Foundation

// MARK: - LayoutPaintPass

extension LayoutTree {
    @MainActor
    func hitTest(_ id: LayoutID, x: CGFloat, y: CGFloat) -> LayoutHit? {
        var first: LayoutHit?
        visitHits(from: id, at: Point(x: x, y: y), { (hit: LayoutHit) -> Bool in
            first = hit
            return false
        })
        return first
    }

    @MainActor
    func hits(_ id: LayoutID, x: CGFloat, y: CGFloat) -> [LayoutHit] {
        var all: [LayoutHit] = []
        visitHits(from: id, at: Point(x: x, y: y), { (hit: LayoutHit) -> Bool in
            all.append(hit)
            return true
        })
        return all
    }

    @MainActor
    private func visitHits(from root: LayoutID, at start: Point, _ goesOn: (LayoutHit) -> Bool) {
        CommittedGeometry.read({ visitBoxes(from: root, at: start, goesOn) })
    }

    @MainActor
    private func visitBoxes(from root: LayoutID, at start: Point, _ goesOn: (LayoutHit) -> Bool) {
        var pending: [HitStep] = [.enter(root, start)]
        while let step: HitStep = pending.popLast() {
            switch step {
            case .enter(let id, let outside):
                let point: Point = pointInside(id, outside)
                let box: OpenHitBox = OpenHitBox(id: id, point: point, inlineBoxes: isLine(id) ? currentInlineBoxes(id) : nil)
                let children: [LayoutID] = hitChildren(of: box)
                guard !children.isEmpty, let childPoint: Point = pointForChildren(of: id, point) else {
                    if !visitOwnBox(box, goesOn) { return }
                    continue
                }
                pending.append(.leave(box))
                for child in paintOrder(children) {
                    pending.append(.enter(child, childPoint))
                }
            case .leave(let box):
                if !visitOwnBox(box, goesOn) { return }
            }
        }
    }

    // CSS 2.1 §9.2.1.1: an anonymous block inherits from the block around it, and every
    // property that does not inherit has its initial value.
    func isAnonymousRun(_ id: LayoutID) -> Bool {
        return isBlock(id) && hasExtraNodes(id) && !inputs.style(domID(of: id)).layout.display.isBlockLevel
    }

    func translation(of id: LayoutID) -> Point? {
        guard !isLine(id), let shift: Point = inputs.style(domID(of: id)).visual.effects.translation else { return nil }
        return isAnonymousBox(id) ? nil : shift
    }

    func isAnonymousBox(_ id: LayoutID) -> Bool {
        return isAnonymousRun(id) || holdsReplacedElement(id)
    }

    private func pointInside(_ id: LayoutID, _ point: Point) -> Point {
        guard let t: Point = translation(of: id) else { return point }
        return Point(x: point.x - t.x, y: point.y - t.y)
    }

    @MainActor
    private func pointForChildren(of id: LayoutID, _ point: Point) -> Point? {
        let scrollsContent: Bool = isBlock(id)
            && domView(id).element != nil
            && domView(id).style.computed.layout.overflow == .scroll
        guard scrollsContent else { return point }
        guard selfRect(id).containsPoint(point.x, point.y) else { return nil }
        return Point(x: point.x, y: point.y + blockScrollOffset(id))
    }

    private func hitChildren(of box: OpenHitBox) -> [LayoutID] {
        let children: [LayoutID] = orderedChildren(of: box.id)
        return box.inlineBoxes == nil ? children : children.filter({ !isText($0) })
    }

    @MainActor
    private func visitOwnBox(_ open: OpenHitBox, _ goesOn: (LayoutHit) -> Bool) -> Bool {
        let id: LayoutID = open.id
        let x: CGFloat = open.point.x
        let y: CGFloat = open.point.y
        if let boxes: [InlineBox] = open.inlineBoxes {
            for box in boxes.reversed() {
                let rect: Rect = Rect(
                    left: box.geometry.x,
                    top: self.y(id) + box.geometry.y,
                    right: box.geometry.x + box.geometry.width,
                    bottom: self.y(id) + box.geometry.y + box.text.font.linespace
                )
                if rect.containsPoint(x, y), canBeHit(box.dom), !goesOn(LayoutHit(layout: id, dom: box.dom)) { return false }
            }
        }

        if isLine(id) {
            for fragment in self[line: id].inlineBoxes.fragments {
                let rect: Rect = fragment.rect.translated(dx: self.x(id), dy: self.y(id))
                if rect.containsPoint(x, y), canBeHit(fragment.dom), !goesOn(LayoutHit(layout: id, dom: fragment.dom)) { return false }
            }
        }

        let owner: NodeID = boxOwner(of: id)
        return !selfRect(id).containsPoint(x, y) || !canBeHit(owner) || goesOn(LayoutHit(layout: id, dom: owner))
    }

    // CSS 2.1 §9.2.1.1: an anonymous block takes its properties from the block around it. Saka also
    // reports that block when the mouse hits the anonymous one, or a line in it, beside its contents.
    private func boxOwner(of id: LayoutID) -> NodeID {
        var box: LayoutID = id
        while isLine(box) || isAnonymousBox(box), let parent: LayoutID = parentID(of: box) {
            box = parent
        }
        return domID(of: box)
    }

    // CSS 2.1 §10.3.4: a block-level replaced element is as wide as an inline one. Saka puts it in a
    // block of the full width, which has margins, but no size, padding, or border of its own.
    func holdsReplacedElement(_ id: LayoutID) -> Bool {
        guard isBlock(id), !hasExtraNodes(id), let tag: String = inputs.tag(domID(of: id)), LayoutInputs.replacedTags.contains(tag) else { return false }
        return tag != "button" || !inputs.children(domID(of: id)).isEmpty
    }

    func sizeAround(_ node: NodeID) -> BoxStyle.Size {
        let box: BoxStyle = inputs.style(node).box
        guard let tag: String = inputs.tag(node), !LayoutInputs.styleSizedTags.contains(tag) else { return BoxStyle.initial.size }
        return box.outerSize
    }

    @MainActor
    func canBeHit(_ node: NodeID) -> Bool {
        return inputs.style(node).text.isVisible && PointerEvents.used(by: node, in: dom) == .auto
    }

    @MainActor
    func linkHref(_ id: LayoutID, x: CGFloat, y: CGFloat) -> String? {
        var current: NodeID? = hitTest(id, x: x, y: y)?.dom
        while let node = current {
            if inputs.tag(node) == "a", let href = inputs.attributes(node)["href"] {
                return href
            }
            current = inputs.parent(node)
        }
        return nil
    }

    func showsTextCursor(at hit: LayoutHit) -> Bool {
        if inputs.text(hit.dom) != nil {
            var current: LayoutID? = hit.layout
            while let id = current {
                if isEmbed(id) { return false }
                current = parentID(of: id)
            }
            return true
        }
        if inputs.tag(hit.dom) == "textarea" { return true }
        if inputs.tag(hit.dom) == "input" {
            return ToggleKind(inputType: inputs.attributes(hit.dom)["type"]) == nil
        }
        var current: NodeID? = hit.dom
        while let node = current {
            if inputs.attributes(node)["contenteditable"] != nil { return true }
            current = inputs.parent(node)
        }
        return false
    }

    func paintOrder(_ children: [LayoutID]) -> [LayoutID] {
        guard
            children.contains(where: {
                paintLevel($0) != .flow
            })
        else { return children }
        return children.enumerated()
            .sorted { a, b in
                let levelA: PaintLevel = paintLevel(a.element)
                let levelB: PaintLevel = paintLevel(b.element)
                return levelA == levelB ? a.offset < b.offset : levelA < levelB
            }
            .map { $0.element }
    }

    private func paintLevel(_ id: LayoutID) -> PaintLevel {
        return isAnonymousRun(id) ? .flow : inputs.style(domID(of: id)).paintLevel
    }
}
