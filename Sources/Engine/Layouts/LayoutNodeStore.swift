import Foundation

// MARK: - LayoutNodeStore

struct LayoutNodeStore {
    var nodes: [LayoutNode] = []
    var payloads: LayoutPayloads = LayoutPayloads()
    var document: DocumentData = DocumentData(pageZoom: 1)

    mutating func add(_ seed: LayoutNodeSeed) -> LayoutID {
        let id: LayoutID = LayoutID(index: nodes.count)
        nodes.append(LayoutNode(kind: payloads.add(seed.payload), dom: seed.dom, links: seed.links, state: seed.state))
        return id
    }

    mutating func remove(_ id: LayoutID) {
        payloads.remove(nodes[id.index].kind)
        nodes[id.index] = .removed(dom: nodes[id.index].dom)
    }
}
