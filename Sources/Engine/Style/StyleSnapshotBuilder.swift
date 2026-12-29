import Foundation

// MARK: - StyleSnapshotBuilder

@MainActor
enum StyleSnapshotBuilder {
    static func build(root: DOMRef) -> StyleSnapshot {
        return build(dom: root.dom)
    }

    static func build(dom: DOMTree) -> StyleSnapshot {
        var nodes: [StyleNode?] = Array(repeating: nil, count: dom.nodeCount)
        var indexByID: [NodeID: Int] = [:]
        dom.forEachNode { id in indexByID[id] = Int(id.raw) }
        dom.forEachNode { id in
            guard let index: Int = indexByID[id] else { return }
            nodes[index] = makeNode(id, dom: dom, indexByID: indexByID)
        }
        let root: Int = indexByID[dom.root] ?? 0
        var snapshot: StyleSnapshot = StyleSnapshot(nodes: nodes, indexByID: indexByID, root: root, revision: dom.revision)
        for index: Int in nodes.indices where nodes[index] != nil { snapshot.linkChildren(of: index) }
        return snapshot
    }

    static func update(_ snapshot: inout StyleSnapshot, dom: DOMTree) {
        guard snapshot.revision != dom.revision else { return }
        let baseline: UInt64 = snapshot.revision
        for raw in snapshot.nodes.count..<max(snapshot.nodes.count, dom.nodeCount) {
            snapshot.indexByID[NodeID(raw: UInt32(raw))] = snapshot.nodes.count
            snapshot.nodes.append(nil)
        }
        var updated: [Int] = []
        for raw in 0..<dom.nodeCount {
            let id: NodeID = NodeID(raw: UInt32(raw))
            guard dom.changeRevision(of: id) > baseline,
                let index: Int = snapshot.indexByID[id]
            else { continue }
            let old: StyleNode? = snapshot.nodes[index]
            var new: StyleNode? = makeNode(id, dom: dom, indexByID: snapshot.indexByID)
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

    private static func makeNode(_ id: NodeID, dom: DOMTree, indexByID: [NodeID: Int]) -> StyleNode? {
        guard dom.node(id) != nil else { return nil }
        let node: DOMRef = dom.ref(id)
        let element: ElementRef? = node.element
        let parent: Int? = dom.parent(of: id).flatMap({ indexByID[$0] })
        let children: [Int] = dom.children(of: id).compactMap({ indexByID[$0] })
        let border: Int? = (dom.shadowRoot(of: id) ?? dom.fragment(id)?.host).flatMap({ indexByID[$0] })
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
