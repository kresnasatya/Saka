// MARK: - DOMNodeStore

struct DOMNodeStore {
    private var nodes: [DOMNode?]
    private var lookup: DOMNodeLookup
    private(set) var revision: UInt64
    private(set) var occupancy: DOMOccupancy

    init(root: DOMNode) {
        self.nodes = [root]
        self.lookup = DOMNodeLookup(styles: StyleStore(), isElement: [root.element != nil], changedAt: [0])
        self.lookup.styles.append()
        self.revision = 0
        self.occupancy = DOMOccupancy()
    }

    // MARK: - Reads

    var count: Int { nodes.count }

    var styleEpoch: UInt64 { lookup.styles.epoch }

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

    subscript(style id: NodeID) -> StyleFields {
        _read {
            precondition(id.raw < nodes.count, "NodeID points at a missing node")
            yield lookup.styles[style: Int(id.raw)]
        }
        _modify {
            guard contains(id) else {
                var ignored: StyleFields = StyleFields()
                yield &ignored
                return
            }
            yield &lookup.styles[style: Int(id.raw)]
        }
    }

    subscript(marks id: NodeID) -> StyleMarks {
        _read {
            precondition(id.raw < nodes.count, "NodeID points at a missing node")
            yield lookup.styles[marks: Int(id.raw)]
        }
        _modify {
            guard contains(id) else {
                var ignored: StyleMarks = StyleMarks()
                yield &ignored
                return
            }
            yield &lookup.styles[marks: Int(id.raw)]
        }
    }

    mutating func adopt(_ new: ResolvedStyle, for id: NodeID) {
        guard contains(id) else { return }
        lookup.styles.adopt(new, at: Int(id.raw))
    }

    mutating func apply(_ declarations: [String: String], parent: ComputedStyle?, for id: NodeID) {
        guard contains(id) else { return }
        lookup.styles.apply(declarations, parent: parent, at: Int(id.raw))
    }

    mutating func set(_ value: AnimatedValue, for property: StyleProperty, of id: NodeID) {
        guard contains(id) else { return }
        lookup.styles.set(value, for: property, at: Int(id.raw))
    }

    mutating func mutateStyle(of id: NodeID, _ body: (inout ComputedStyle) -> Void) {
        guard contains(id) else { return }
        lookup.styles.mutate(at: Int(id.raw), body)
    }

    mutating func reapplyInherited(of id: NodeID, parent: ComputedStyle?, in around: StyleSurroundings) -> Bool? {
        guard contains(id) else { return nil }
        return lookup.styles.reapplyInherited(at: Int(id.raw), parent: parent, in: around)
    }

    func changeRevision(of id: NodeID) -> UInt64 {
        return id.raw < nodes.count ? lookup.changedAt[Int(id.raw)] : revision
    }

    // MARK: - Changes

    mutating func add(_ node: DOMNode) -> NodeID {
        occupancy.count += 1
        revision += 1
        if let index: Int = occupancy.vacant.take() {
            nodes[index] = node
            lookup.styles.reset(at: index)
            lookup.isElement[index] = node.element != nil
            lookup.changedAt[index] = revision
            return NodeID(index: index)
        }
        nodes.append(node)
        lookup.styles.append()
        lookup.isElement.append(node.element != nil)
        lookup.changedAt.append(revision)
        return NodeID(index: nodes.count - 1)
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
        lookup.styles.reset(at: Int(id.raw))
        lookup.isElement[Int(id.raw)] = false
        revision += 1
        lookup.changedAt[Int(id.raw)] = revision
        occupancy.count -= 1
        occupancy.vacant.rest(id.index)
    }

    mutating func reuseRested() {
        occupancy.vacant.reuseRested()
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
    var vacant: VacantSlots = VacantSlots()
}

// MARK: - VacantSlots

struct VacantSlots {
    private var ready: [UInt32] = []
    private var resting: [UInt32] = []

    mutating func take() -> Int? {
        return ready.popLast().map({ Int($0) })
    }

    mutating func rest(_ index: Int) {
        resting.append(UInt32(index))
    }

    mutating func reuseRested() {
        ready += resting
        resting.removeAll(keepingCapacity: true)
    }
}

// MARK: - DOMNodeLookup

private struct DOMNodeLookup {
    var styles: StyleStore
    var isElement: [Bool]
    var changedAt: [UInt64]
}
