// MARK: - ComplexSelector
// Selectors 4 §3.1: compound selectors separated by combinators. `combinators[n]` stands between `selectors[n]` and `selectors[n + 1]`.
struct ComplexSelector: CSSSelector {
    let selectors: [any CSSSelector]
    let combinators: [Combinator]
    var priority: Int { selectors.reduce(0, { $0 + $1.priority }) }
    var hasSelectors: [HasSelector] { selectors.flatMap { $0.hasSelectors } }
    var key: SelectorKey { selectors.last?.key ?? .universal }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        guard selectors.last!.matches(snapshot, index) else { return false }

        var step: Int = selectors.count - 2
        var current: Int? = snapshot.parent(of: index)
        var retry: (step: Int, from: Int?)? = nil
        while step >= 0 {
            guard let ancestor: Int = current else { return false }
            let isDescendant: Bool = combinators[step] == .descendant
            if selectors[step].matches(snapshot, ancestor) {
                current = snapshot.parent(of: ancestor)
                if isDescendant { retry = (step: step, from: current) }
                step -= 1
            } else if isDescendant {
                current = snapshot.parent(of: ancestor)
            } else if let last: (step: Int, from: Int?) = retry {
                step = last.step
                current = last.from
            } else {
                return false
            }
        }
        return true
    }
}
