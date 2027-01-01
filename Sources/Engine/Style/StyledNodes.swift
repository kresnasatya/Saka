// MARK: - StyledNodes

struct StyledNodes {
    private static let none: Int32 = -1

    private(set) var ids: [NodeID] = []
    var fields: [StyleFields] = []
    private var slots: [Int32]
    private(set) var bases: [UInt64] = []

    init(nodeCount: Int) {
        self.slots = Array(repeating: Self.none, count: nodeCount)
    }

    var count: Int { ids.count }

    func slot(of index: Int) -> Int? {
        let slot: Int32 = slots[index]
        return slot == Self.none ? nil : Int(slot)
    }

    mutating func append(_ index: Int, _ style: StyleFields, base: UInt64) -> Int {
        let slot: Int = ids.count
        bases.append(base)
        slots[index] = Int32(slot)
        ids.append(NodeID(index: index))
        fields.append(style)
        return slot
    }
}
