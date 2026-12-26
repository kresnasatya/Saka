// MARK: - ShadowStyles

struct ShadowStyles {
    var trees: [NodeID: ShadowTreeStyles]
    var userAgent: RuleIndex
    var isUsed: Bool

    init() {
        self.trees = [:]
        self.userAgent = RuleIndex(rules: [])
        self.isUsed = false
    }

    mutating func buildIndexes(from documentRules: [RuleIndex.Rule]) {
        guard isUsed else { return }
        userAgent = RuleIndex(rules: documentRules.filter({ ($0.1 as? OriginSelector)?.origin == .userAgent }))
        for root: NodeID in trees.keys {
            trees[root]?.buildIndex()
        }
    }

    var rules: [RuleIndex.Rule] {
        return trees.values.flatMap({ $0.index.orderedRules })
    }
}

// MARK: - ShadowTreeStyles

struct ShadowTreeStyles {
    var rules: [RuleIndex.Rule] = []
    var keyframes: [String: [Keyframe]] = [:]
    private(set) var index: RuleIndex = RuleIndex(rules: [])

    mutating func buildIndex() {
        index = RuleIndex(rules: CascadeOrder.sorted(rules))
    }
}
