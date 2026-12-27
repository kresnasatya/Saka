// MARK: - Frame adoption

extension Frame {
    // DOM §4.5 "adopt"
    func adopt(_ node: NodeID, from source: Frame) -> [(old: NodeID, new: NodeID)] {
        guard source.dom.contains(node), node != source.dom.root, !isShown(inside: node, of: source) else { return [] }
        let moved: [(old: NodeID, new: NodeID)] = dom.copy(node, from: source.dom)
        for (old, new): (NodeID, NodeID) in moved where source.state.document.resources.scripts.started.contains(old) {
            state.document.resources.scripts.started.insert(new)
        }
        for (old, new): (NodeID, NodeID) in moved where dom.tag(of: new) == "img" { adoptImage(new, from: old, of: source) }
        if moved.contains(where: { dom.shadowRoot(of: $0.new) != nil }) { noteShadowTree() }
        if let parent: NodeID = source.dom.parent(of: node) { _ = source.removeNode(node, from: parent) }
        return moved
    }

    private func isShown(inside node: NodeID, of source: Frame) -> Bool {
        guard let parent: Frame = parentFrame, let element: NodeID = links.element else { return false }
        if parent === source { return source.dom.isInclusiveAncestor(node, of: element) }
        return parent.isShown(inside: node, of: source)
    }
}
