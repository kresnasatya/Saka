// MARK: - Frame adoption

extension Frame {
    // DOM §4.5 "adopt"
    func adopt(_ node: NodeID, from source: Frame) -> [(old: NodeID, new: NodeID)] {
        guard source.dom.contains(node), node != source.dom.root, !isShown(inside: node, of: source) else { return [] }
        let moved: [(old: NodeID, new: NodeID)] = dom.copy(node, from: source.dom)
        for (old, new): (NodeID, NodeID) in moved where dom.tag(of: new) == "script" { adoptScript(new, from: old, of: source) }
        for (old, new): (NodeID, NodeID) in moved where dom.tag(of: new) == "img" { adoptImage(new, from: old, of: source) }
        for (old, new): (NodeID, NodeID) in moved where dom.tag(of: new) == "canvas" { adoptCanvas(new, from: old, of: source) }
        if moved.contains(where: { dom.shadowRoot(of: $0.new) != nil }) { noteShadowTree() }
        if let parent: NodeID = source.dom.parent(of: node) { _ = source.removeNode(node, from: parent) }
        return moved
    }

    // HTML §4.12.5: a canvas keeps its context, and only one document has it.
    private func adoptCanvas(_ new: NodeID, from old: NodeID, of source: Frame) {
        dom.side.embeds.canvases.contexts[new] = source.dom.side.embeds.canvases.contexts.removeValue(forKey: old)
    }

    private func isShown(inside node: NodeID, of source: Frame) -> Bool {
        guard let parent: Frame = parentFrame, let element: NodeID = links.element else { return false }
        if parent === source { return source.dom.isInclusiveAncestor(node, of: element) }
        return parent.isShown(inside: node, of: source)
    }
}
