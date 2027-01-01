// MARK: - RelationChanges

struct RelationChanges {
    private(set) var validity: [(id: NodeID, isValid: Bool?)] = []
    private(set) var satisfiedHas: [(id: NodeID, satisfied: Set<Int>)] = []

    init(snapshot: inout StyleSnapshot, shownValidity: [NodeID: Bool]?, selectors: [HasSelector]) {
        if let shownValidity {
            for index: Int in snapshot.nodes.indices {
                guard let node: StyleNode = snapshot.nodes[index] else { continue }
                let found: Bool? = shownValidity[node.identity.id]
                guard node.state.isValid != found else { continue }
                validity.append((id: node.identity.id, isValid: found))
                snapshot.nodes[index]?.state.isValid = found
            }
        }
        guard !selectors.isEmpty else { return }
        let before: [Set<Int>] = snapshot.nodes.map({ $0?.state.satisfiedHas ?? [] })
        fillHas(&snapshot, selectors: selectors)
        var order: [Int] = []
        snapshot.preorder(from: snapshot.root, into: &order)
        for index: Int in order {
            let satisfied: Set<Int> = snapshot.node(index).state.satisfiedHas
            guard before[index] != satisfied else { continue }
            satisfiedHas.append((id: NodeID(index: index), satisfied: satisfied))
        }
    }
}
