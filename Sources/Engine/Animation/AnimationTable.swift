// MARK: - AnimationTable

struct AnimationTable {
    private var running: [NodeID: [AnimationKey: Animation]] = [:]

    var isEmpty: Bool { running.isEmpty }
    var nodes: [NodeID] { Array(running.keys) }

    subscript(id: NodeID) -> [AnimationKey: Animation] { running[id] ?? [:] }

    mutating func set(_ animations: [AnimationKey: Animation], of id: NodeID) {
        running[id] = animations.isEmpty ? nil : animations
    }

    mutating func add(_ animation: Animation, key: AnimationKey, to id: NodeID) -> Bool {
        return running[id, default: [:]].updateValue(animation, forKey: key) == nil
    }

    mutating func remove(_ key: AnimationKey, from id: NodeID) -> Animation? {
        let removed: Animation? = running[id]?.removeValue(forKey: key)
        if running[id]?.isEmpty == true { running[id] = nil }
        return removed
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !running.isEmpty else { return }
        for id: NodeID in freed { running[id] = nil }
    }
}
