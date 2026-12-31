import Foundation

// MARK: - LayoutPaintPass

extension LayoutTree {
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
