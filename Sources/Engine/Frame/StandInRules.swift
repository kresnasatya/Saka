// MARK: - StandInRules

struct StandInRules {
    let cascade: StyleCascade
    let keyframes: KeyframeSheets?
    let pointerReachesOthers: Bool

    func keyframes(running: AnimationTable) -> KeyframeContext? {
        return keyframes.map({ KeyframeContext(sheets: $0, running: running) })
    }

    func updateHas(in snapshot: inout StyleSnapshot) {
        let indexes: [RuleIndex] = [cascade.rules.document] + Array(cascade.rules.shadows.values)
        let selectors: [HasSelector] = indexes.flatMap({ $0.orderedRules.flatMap({ $0.1.hasSelectors }) })
        _ = RelationChanges(snapshot: &snapshot, shownValidity: nil, selectors: selectors)
    }
}
