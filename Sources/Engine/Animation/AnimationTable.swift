import Foundation

// MARK: - AnimationTable

struct AnimationTable {
    private var running: [NodeID: [AnimationKey: StyleAnimation]] = [:]

    var isEmpty: Bool { running.isEmpty }
    var nodes: [NodeID] { Array(running.keys) }

    subscript(id: NodeID) -> [AnimationKey: StyleAnimation] { running[id] ?? [:] }

    func animates(_ property: StyleProperty, _ id: NodeID) -> Bool {
        return running[id]?.keys.contains(where: { (key: AnimationKey) -> Bool in key.property == property }) ?? false
    }

    func nodes(animating property: StyleProperty) -> Set<NodeID> {
        return Set(running.keys.filter({ animates(property, $0) }))
    }

    mutating func set(_ animations: [AnimationKey: StyleAnimation], of id: NodeID) {
        running[id] = animations.isEmpty ? nil : animations
    }

    mutating func add(_ animation: StyleAnimation, key: AnimationKey, to id: NodeID) -> Bool {
        return running[id, default: [:]].updateValue(animation, forKey: key) == nil
    }

    mutating func begin(at time: TimeInterval) {
        for id: NodeID in Array(running.keys) {
            for key: AnimationKey in Array(running[id, default: [:]].keys) where running[id]?[key]?.start == nil { running[id]?[key]?.begin(at: time) }
        }
    }

    mutating func advance(_ key: AnimationKey, of id: NodeID, to time: TimeInterval) -> AnimatedValue? {
        return running[id]?[key]?.advance(to: time)
    }

    mutating func remove(_ key: AnimationKey, from id: NodeID) -> StyleAnimation? {
        let removed: StyleAnimation? = running[id]?.removeValue(forKey: key)
        if running[id]?.isEmpty == true { running[id] = nil }
        return removed
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !running.isEmpty else { return }
        for id: NodeID in freed { running[id] = nil }
    }
}
