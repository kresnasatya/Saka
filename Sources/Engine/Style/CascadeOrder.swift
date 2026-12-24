import Foundation

// MARK: - CascadeOrder

// CSS Cascade 5 §6.1: origin and importance come first, then the layer, then specificity,
// then the order of appearance.
struct CascadeOrder {
    private let ranks: [CascadeLayer: Int]

    static func sorted(_ rules: [RuleIndex.Rule]) -> [RuleIndex.Rule] {
        let order: CascadeOrder = CascadeOrder(rules)
        let keys: [Key] = rules.enumerated().map({ (index: Int, rule: RuleIndex.Rule) -> Key in order.key(of: rule.1, at: index) })
        return keys.sorted().map({ rules[$0.position] })
    }

    // CSS Cascade 5 §6.4.3: layers rank by first appearance, grouped within their parent,
    // whose own rules come after them.
    private init(_ rules: [RuleIndex.Rule]) {
        var appearance: [CascadeLayer: Int] = [:]
        for rule: RuleIndex.Rule in rules {
            guard let layer: CascadeLayer = (rule.1 as? OriginSelector)?.layer, appearance[layer] == nil else { continue }
            for length: Int in 1...layer.path.count {
                let prefix: CascadeLayer = CascadeLayer(path: Array(layer.path.prefix(length)))
                if appearance[prefix] == nil { appearance[prefix] = appearance.count }
            }
        }
        let placed: [(layer: CascadeLayer, place: [Int])] = appearance.keys.map({ (layer: CascadeLayer) in
            let ancestors: [Int] = (1...layer.path.count).map({ (length: Int) -> Int in
                appearance[CascadeLayer(path: Array(layer.path.prefix(length)))] ?? 0
            })
            return (layer: layer, place: ancestors + [Int.max])
        })
        var ranks: [CascadeLayer: Int] = [:]
        for entry in placed.sorted(by: { $0.place.lexicographicallyPrecedes($1.place) }) {
            ranks[entry.layer] = ranks.count
        }
        self.ranks = ranks
    }

    // CSS Cascade 5 §6.1: rules outside a layer are in a final one, and for important rules
    // the earliest layer wins.
    private func key(of selector: any CSSSelector, at position: Int) -> Key {
        guard let selector: OriginSelector = selector as? OriginSelector else {
            return Key(origin: OriginSelector.normalAuthor, layer: ranks.count, specificity: selector.priority, position: position)
        }
        let rank: Int = selector.layer.flatMap({ ranks[$0] }) ?? ranks.count
        return Key(
            origin: selector.precedence,
            layer: selector.isImportant ? ranks.count - rank : rank,
            specificity: selector.priority,
            position: position
        )
    }

    private struct Key: Comparable {
        let origin: Int
        let layer: Int
        let specificity: Int
        let position: Int

        static func < (left: Key, right: Key) -> Bool {
            return (left.origin, left.layer, left.specificity, left.position)
                < (right.origin, right.layer, right.specificity, right.position)
        }
    }
}
