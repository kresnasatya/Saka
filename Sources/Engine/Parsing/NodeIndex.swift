// MARK: - NodeIndex

struct NodeIndex {
    private(set) var iframes: [NodeID] = []
    var animations: AnimationTable = AnimationTable()
    private var named: [String: [NodeID]] = [:]
    private var visited: Set<NodeID> = []

    func holders(of name: String) -> [NodeID] {
        return named[name] ?? []
    }

    func isVisited(_ id: NodeID) -> Bool {
        return visited.contains(id)
    }

    mutating func setVisited(_ isVisited: Bool, _ id: NodeID) {
        if isVisited { visited.insert(id) } else { visited.remove(id) }
    }

    mutating func addIframe(_ id: NodeID) {
        iframes.append(id)
    }

    mutating func rename(_ id: NodeID, from old: String?, to new: String?) {
        guard old != new else { return }
        if let old: String, let index: Int = named[old]?.firstIndex(of: id) {
            named[old]?.remove(at: index)
            if named[old]?.isEmpty == true { named[old] = nil }
        }
        if let new: String, !new.isEmpty { named[new, default: []].append(id) }
    }

    mutating func forget(_ freed: [NodeID]) {
        animations.forget(freed)
        if !visited.isEmpty { visited.subtract(freed) }
        guard !iframes.isEmpty else { return }
        let gone: Set<NodeID> = Set(freed)
        iframes.removeAll(where: { gone.contains($0) })
    }
}
