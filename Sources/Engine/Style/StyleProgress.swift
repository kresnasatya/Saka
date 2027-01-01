// MARK: - StyleProgress

struct StyleProgress {
    var ancestorKeys: AncestorSelectorKeys = AncestorSelectorKeys()
    var applied: AppliedStyles = AppliedStyles()
    var surroundings: StyleSurroundings
    var tree: NodeID?
}
