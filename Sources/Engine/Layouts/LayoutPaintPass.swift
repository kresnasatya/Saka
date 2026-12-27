import Foundation

// MARK: - LayoutPaintPass

extension LayoutTree {
    @MainActor
    func hitTest(_ id: LayoutID, x: CGFloat, y: CGFloat) -> LayoutHit? {
        return CommittedGeometry.read({ hitTestBoxes(from: id, at: Point(x: x, y: y)) })
    }

    @MainActor
    private func hitTestBoxes(from root: LayoutID, at start: Point) -> LayoutHit? {
        var pending: [HitStep] = [.enter(root, start)]
        while let step: HitStep = pending.popLast() {
            switch step {
            case .enter(let id, let outside):
                let point: Point = pointInside(id, outside)
                let box: OpenHitBox = OpenHitBox(id: id, point: point, inlineBoxes: isLine(id) ? currentInlineBoxes(id) : nil)
                let children: [LayoutID] = hitChildren(of: box)
                guard !children.isEmpty, let childPoint: Point = pointForChildren(of: id, point) else {
                    if let hit: LayoutHit = hitOwnBox(box) { return hit }
                    continue
                }
                pending.append(.leave(box))
                for child in paintOrder(children) {
                    pending.append(.enter(child, childPoint))
                }
            case .leave(let box):
                if let hit: LayoutHit = hitOwnBox(box) { return hit }
            }
        }
        return nil
    }

    // CSS 2.1 §9.2.1.1: an anonymous block inherits from the block around it, and every
    // property that does not inherit has its initial value.
    func isAnonymousRun(_ id: LayoutID) -> Bool {
        return isBlock(id) && hasExtraNodes(id) && !inputs.style(domID(of: id)).layout.display.isBlockLevel
    }

    func translation(of id: LayoutID) -> Point? {
        guard !isLine(id), let shift: Point = inputs.style(domID(of: id)).visual.effects.translation else { return nil }
        return isAnonymousRun(id) ? nil : shift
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
        let children: [LayoutID] = childrenIDs(of: box.id)
        return box.inlineBoxes == nil ? children : children.filter({ !isText($0) })
    }

    @MainActor
    private func hitOwnBox(_ open: OpenHitBox) -> LayoutHit? {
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
                if rect.containsPoint(x, y), canBeHit(box.dom) {
                    return LayoutHit(layout: id, dom: box.dom)
                }
            }
        }

        if isLine(id) {
            for fragment in self[line: id].inlineBoxes.fragments {
                let rect: Rect = fragment.rect.translated(dx: self.x(id), dy: self.y(id))
                if rect.containsPoint(x, y), canBeHit(fragment.dom) {
                    return LayoutHit(layout: id, dom: fragment.dom)
                }
            }
        }

        if selfRect(id).containsPoint(x, y), canBeHit(domID(of: id)) {
            return LayoutHit(layout: id, dom: domID(of: id))
        }

        return nil
    }

    @MainActor
    private func canBeHit(_ node: NodeID) -> Bool {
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
        if inputs.tag(hit.dom) == "input" {
            return inputs.attributes(hit.dom)["type"] != "checkbox"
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
                inputs.style(domID(of: $0)).layout.position.kind != .staticFlow
            })
        else { return children }
        return children.enumerated()
            .sorted { a, b in
                let za: Int = zIndex(a.element)
                let zb: Int = zIndex(b.element)
                return za == zb ? a.offset < b.offset : za < zb
            }
            .map { $0.element }
    }

    private func zIndex(_ id: LayoutID) -> Int {
        let layout: LayoutStyle = inputs.style(domID(of: id)).layout
        guard layout.position.kind != .staticFlow else { return 0 }
        return layout.zIndex ?? 0
    }
}
