import Foundation

// MARK: - LayoutDomChanges

struct LayoutDomChanges {
    var nodes: [LayoutDomNode]
    var key: LayoutInputsKey
    var facts: LayoutDomFacts

    var count: Int { facts.count }
    var mode: DocumentMode { facts.mode }
    var reusesPrevious: Bool { facts.reusesPrevious }

    static func collect(dom: DOMTree, previous: LayoutInputs?) -> LayoutDomChanges {
        let baseline: UInt64
        let reuses: Bool
        if let previous, let key: LayoutInputsKey = previous.key,
            key.document == dom.id,
            key.imageRevision == dom.side.images.revision
        {
            baseline = key.domRevision
            reuses = true
        } else {
            baseline = 0
            reuses = false
        }
        var nodes: [LayoutDomNode] = []
        let previousCount: Int = previous?.nodes.count ?? 0
        for index: Int in 0..<dom.nodeCount {
            let id: NodeID = NodeID(raw: UInt32(index))
            let isKnown: Bool = reuses && index < previousCount && previous?.nodes[index] != nil
            guard dom.changeRevision(of: id) > baseline || !isKnown else { continue }
            nodes.append(LayoutDomNode(id: id, part: part(of: id, in: dom)))
        }
        let key: LayoutInputsKey = LayoutInputsKey(
            document: dom.id,
            domRevision: dom.revision,
            imageRevision: dom.side.images.revision,
            styleEpoch: dom.styleEpoch
        )
        return LayoutDomChanges(nodes: nodes, key: key, facts: LayoutDomFacts(count: dom.nodeCount, mode: dom.mode, reusesPrevious: reuses))
    }

    private static func part(of id: NodeID, in dom: DOMTree) -> LayoutDomPart? {
        guard let node: DOMNode = dom.node(id) else { return nil }
        let element: ElementData? = node.element
        let ref: DOMRef = dom.ref(id)
        return LayoutDomPart(
            node: LayoutInputNode(
                parent: dom.flatParent(of: id),
                children: renderedChildren(of: id, in: dom),
                isFocused: ref.isFocused,
                isFocusVisible: ref.isFocusVisible
            ),
            content: LayoutInputContent(
                tag: element?.tag,
                attributes: element?.attributes ?? [:],
                text: node.text?.text,
                isChecked: element?.isChecked ?? false
            ),
            media: LayoutInputMedia(
                image: ref.element?.image,
                isIframe: element?.tag == "iframe",
                isCanvas: element?.tag == "canvas",
                forcedColors: false
            )
        )
    }

    private static func renderedChildren(of id: NodeID, in dom: DOMTree) -> [NodeID] {
        let children: [NodeID] = dom.flatChildren(of: id)
        guard children.contains(where: { dom.isComment($0) }) else { return children }
        return children.filter({ !dom.isComment($0) })
    }
}

// MARK: - LayoutDomFacts

struct LayoutDomFacts {
    let count: Int
    let mode: DocumentMode
    let reusesPrevious: Bool
}

// MARK: - LayoutDomNode

struct LayoutDomNode {
    let id: NodeID
    let part: LayoutDomPart?
}

// MARK: - LayoutDomPart

struct LayoutDomPart {
    let node: LayoutInputNode
    let content: LayoutInputContent
    let media: LayoutInputMedia
}
