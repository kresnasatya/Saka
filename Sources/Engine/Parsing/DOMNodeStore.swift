// MARK: - DOMNodeStore

@MainActor
struct DOMNodeStore {
    private static let freedStyle: StyleFields = StyleFields(epoch: StyleEpoch())

    private var nodes: [DOMNode?]
    private var lookup: DOMNodeLookup
    private(set) var revision: UInt64
    private(set) var occupancy: DOMOccupancy

    init(root: DOMNode) {
        self.nodes = [root]
        self.lookup = DOMNodeLookup(styles: [root.base.style], isElement: [root.element != nil], changedAt: [0])
        self.revision = 0
        self.occupancy = DOMOccupancy()
    }

    // MARK: - Reads

    var count: Int { nodes.count }

    subscript(id: NodeID) -> DOMNode? {
        guard id.raw < nodes.count else { return nil }
        return nodes[Int(id.raw)]
    }

    func contains(_ id: NodeID) -> Bool {
        return id.raw < nodes.count && nodes[Int(id.raw)] != nil
    }

    func isElement(_ id: NodeID) -> Bool {
        return id.raw < nodes.count && lookup.isElement[Int(id.raw)]
    }

    func style(of id: NodeID) -> StyleFields {
        guard id.raw < nodes.count else {
            preconditionFailure("NodeID points at a missing node")
        }
        return lookup.styles[Int(id.raw)]
    }

    func changeRevision(of id: NodeID) -> UInt64 {
        return id.raw < nodes.count ? lookup.changedAt[Int(id.raw)] : revision
    }

    // MARK: - Changes

    mutating func add(_ node: DOMNode) -> NodeID {
        let id: NodeID = NodeID(raw: UInt32(nodes.count))
        nodes.append(node)
        lookup.styles.append(node.base.style)
        lookup.isElement.append(node.element != nil)
        revision += 1
        lookup.changedAt.append(revision)
        occupancy.count += 1
        return id
    }

    mutating func mutate(_ id: NodeID, _ body: (inout DOMNode) -> Void) {
        guard contains(id) else { return }
        body(&nodes[Int(id.raw)]!)
        revision += 1
        lookup.changedAt[Int(id.raw)] = revision
    }

    mutating func free(_ id: NodeID) {
        guard contains(id) else { return }
        nodes[Int(id.raw)] = nil
        lookup.styles[Int(id.raw)] = Self.freedStyle
        lookup.isElement[Int(id.raw)] = false
        revision += 1
        lookup.changedAt[Int(id.raw)] = revision
        occupancy.count -= 1
    }

    mutating func scheduleNextRelease() {
        occupancy.limit = max(DOMOccupancy.smallestLimit, occupancy.count * 2)
    }
}

// MARK: - DOMOccupancy

struct DOMOccupancy {
    static let smallestLimit: Int = 256

    var count: Int = 1
    var limit: Int = Self.smallestLimit
}

// MARK: - DOMNodeLookup

private struct DOMNodeLookup {
    var styles: [StyleFields]
    var isElement: [Bool]
    var changedAt: [UInt64]
}
