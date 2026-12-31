import Foundation

// MARK: - LayoutNodeStore

struct LayoutNodeStore {
    var nodes: [LayoutNode] = []
    var payloads: LayoutPayloads = LayoutPayloads()
    var document: DocumentData = DocumentData(pageZoom: 1)
    private var slots: SlotList = SlotList()

    mutating func add(_ seed: LayoutNodeSeed) -> LayoutID {
        let node: LayoutNode = LayoutNode(kind: payloads.add(seed.payload), dom: seed.dom, links: seed.links, state: seed.state)
        if let index: Int = slots.take() {
            nodes[index] = node
            return LayoutID(index: index)
        }
        nodes.append(node)
        slots.add()
        return LayoutID(index: nodes.count - 1)
    }

    mutating func remove(_ id: LayoutID) {
        payloads.remove(nodes[id.index].kind)
        nodes[id.index] = .removed(dom: nodes[id.index].dom)
        slots.release(id.index)
    }

    func handle(_ id: LayoutID) -> LayoutHandle {
        return LayoutHandle(id: id, generation: slots.generation(of: id.index))
    }

    func resolve(_ handle: LayoutHandle) -> LayoutID? {
        return slots.generation(of: handle.id.index) == handle.generation ? handle.id : nil
    }
}
