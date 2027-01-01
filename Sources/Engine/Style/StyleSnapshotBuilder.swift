import Foundation

// MARK: - StyleSnapshotBuilder

enum StyleSnapshotBuilder {
    static func build(root: DOMRef) -> StyleSnapshot {
        return build(dom: root.dom)
    }

    static func build(dom: DOMTree) -> StyleSnapshot {
        var nodes: [StyleNode?] = Array(repeating: nil, count: dom.nodeCount)
        dom.forEachNode { id in nodes[id.index] = makeNode(id, dom: dom) }
        var snapshot: StyleSnapshot = StyleSnapshot(nodes: nodes, root: dom.root.index, revision: dom.revision, isQuirky: dom.isQuirky)
        for index: Int in snapshot.nodes.indices where snapshot.nodes[index] != nil { snapshot.linkChildren(of: index) }
        return snapshot
    }

    static func update(_ snapshot: inout StyleSnapshot, dom: DOMTree) {
        guard snapshot.revision != dom.revision else { return }
        let baseline: UInt64 = snapshot.revision
        let added: Int = dom.nodeCount - snapshot.nodes.count
        if added > 0 { snapshot.nodes.append(contentsOf: repeatElement(nil, count: added)) }
        var updated: [Int] = []
        for index in 0..<dom.nodeCount {
            let id: NodeID = NodeID(index: index)
            guard dom.changeRevision(of: id) > baseline else { continue }
            let old: StyleNode? = snapshot.nodes[index]
            var new: StyleNode? = makeNode(id, dom: dom)
            if let parent: NodeID = new?.identity.parent, parent == old?.identity.parent { new?.previousElement = old?.previousElement }
            snapshot.nodes[index] = new
            updated.append(index)
        }
        for index: Int in updated where snapshot.nodes[index] != nil { snapshot.linkChildren(of: index) }
        if !updated.isEmpty {
            profiler.count("style.snapshot.nodes.updated", by: updated.count)
        }
        snapshot.revision = dom.revision
        snapshot.isQuirky = dom.isQuirky
    }

    private static func makeNode(_ id: NodeID, dom: DOMTree) -> StyleNode? {
        guard dom.node(id) != nil else { return nil }
        let node: DOMRef = dom.ref(id)
        let element: ElementRef? = node.element
        return StyleNode(
            identity: StyleIdentity(
                id: id,
                parent: dom.parent(of: id),
                children: dom.children(of: id),
                border: dom.shadowRoot(of: id) ?? dom.fragment(id)?.host
            ),
            content: StyleContent(
                tag: element?.tag,
                attributes: element?.attributes ?? [:],
                text: node.text?.text
            ),
            state: StyleState(
                interaction: dom.flags(of: id).interaction,
                isChecked: element?.isChecked ?? false,
                satisfiedHas: node.satisfiedHas,
                isValid: dom.flags(of: id).isValid
            )
        )
    }
}
