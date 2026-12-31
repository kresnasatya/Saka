// MARK: - NodeIndex

struct NodeIndex {
    private(set) var iframes: [NodeID] = []
    private(set) var animated: Set<NodeID> = []
    private var named: [String: [NodeID]] = [:]

    func holders(of name: String) -> [NodeID] {
        return named[name] ?? []
    }

    mutating func addIframe(_ id: NodeID) {
        iframes.append(id)
    }

    mutating func setAnimated(_ isAnimated: Bool, _ id: NodeID) {
        if isAnimated { animated.insert(id) } else { animated.remove(id) }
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
        if !animated.isEmpty { animated.subtract(freed) }
        guard !iframes.isEmpty else { return }
        let gone: Set<NodeID> = Set(freed)
        iframes.removeAll(where: { gone.contains($0) })
    }
}
