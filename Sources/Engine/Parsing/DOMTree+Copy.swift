// MARK: - Copies from another tree

extension DOMTree {
    func copy(_ top: NodeID, from source: DOMTree) -> [(old: NodeID, new: NodeID)] {
        var copied: [(old: NodeID, new: NodeID)] = []
        var pending: [(old: NodeID, parent: NodeID?)] = [(top, nil)]
        while let (old, parent): (NodeID, NodeID?) = pending.popLast() {
            guard let new: NodeID = copyNode(old, from: source) else { continue }
            copied.append((old, new))
            if let parent: NodeID { append(new, to: parent) }
            pending += source.children(of: old).reversed().map({ ($0, new) })
            if let contents: NodeID = source.templateContents(of: old), let copy: NodeID = templateContents(of: new) {
                copied.append((contents, copy))
                pending += source.children(of: contents).reversed().map({ ($0, copy) })
            }
            guard let shadow: NodeID = source.shadowRoot(of: old), let mode: DOMFragmentData.Mode = source.fragment(shadow)?.mode,
                let root: NodeID = attachShadow(to: new, mode: mode)
            else { continue }
            copied.append((shadow, root))
            pending += source.children(of: shadow).reversed().map({ ($0, root) })
        }
        return copied
    }

    private func copyNode(_ id: NodeID, from source: DOMTree) -> NodeID? {
        guard let node: DOMNode = source.node(id) else { return nil }
        switch node.kind {
        case .element(let data):
            let copy: NodeID = createElement(tag: data.tag, list: data.list)
            setCheckedness(data.checkedness, of: copy)
            if let nonce: String = data.slots.nonce { setNonce(nonce, of: copy) }
            if data.slots.isVisitedLink { setVisitedLink(true, of: copy) }
            copySideTables(id, from: source, to: copy)
            return copy
        case .text(let data):
            return createText(data.text)
        case .comment(let data):
            return createComment(data.data)
        case .doctype(let data):
            return createDoctype(data)
        case .fragment(let data):
            return data.host == nil ? createFragment(DOMFragmentData()) : nil
        }
    }

    private func copySideTables(_ id: NodeID, from source: DOMTree, to copy: NodeID) {
        if let image: PageImage = source.side.images.images[id] {
            side.images.images[copy] = image
            side.images.revision &+= 1
        }
        if let context: CanvasRenderingContext2D = source.side.embeds.canvases.contexts[id] { side.embeds.canvases.contexts[copy] = context }
    }
}
