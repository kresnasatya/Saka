import Foundation

// MARK: - StyleSnapshotBuilder

@MainActor
enum StyleSnapshotBuilder {
    static func build(root: DOMRef) -> StyleSnapshot {
        return build(dom: root.dom)
    }

    static func build(dom: DOMTree) -> StyleSnapshot {
        var nodes: [StyleNode?] = Array(repeating: nil, count: dom.nodeCount)
        dom.forEachNode { id in nodes[Int(id.raw)] = makeNode(id, dom: dom) }
        var snapshot: StyleSnapshot = StyleSnapshot(nodes: nodes, root: Int(dom.root.raw), revision: dom.revision)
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
            let id: NodeID = NodeID(raw: UInt32(index))
            guard dom.changeRevision(of: id) > baseline else { continue }
            let old: StyleNode? = snapshot.nodes[index]
            var new: StyleNode? = makeNode(id, dom: dom)
            if let parent: Int = new?.identity.parent, parent == old?.identity.parent { new?.previousElement = old?.previousElement }
            snapshot.nodes[index] = new
            updated.append(index)
        }
        for index: Int in updated where snapshot.nodes[index] != nil { snapshot.linkChildren(of: index) }
        if !updated.isEmpty {
            profiler.count("style.snapshot.nodes.updated", by: updated.count)
        }
        snapshot.revision = dom.revision
    }

    private static func makeNode(_ id: NodeID, dom: DOMTree) -> StyleNode? {
        guard dom.node(id) != nil else { return nil }
        let node: DOMRef = dom.ref(id)
        let element: ElementRef? = node.element
        let parent: Int? = dom.parent(of: id).map({ Int($0.raw) })
        let children: [Int] = dom.children(of: id).map({ Int($0.raw) })
        let border: Int? = (dom.shadowRoot(of: id) ?? dom.fragment(id)?.host).map({ Int($0.raw) })
        return StyleNode(
            identity: StyleIdentity(id: id, parent: parent, children: children, border: border),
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
