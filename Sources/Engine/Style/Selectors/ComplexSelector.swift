// MARK: - ComplexSelector
// Selectors 4 §3.1: compound selectors separated by combinators. `combinators[n]` stands between `selectors[n]` and `selectors[n + 1]`.
struct ComplexSelector: CSSSelector {
    private typealias Position = (step: Int, index: Int)

    let selectors: [any CSSSelector]
    let combinators: [Combinator]
    var priority: Int { selectors.reduce(0, { $0 + $1.priority }) }
    var hasSelectors: [HasSelector] { selectors.flatMap { $0.hasSelectors } }
    var key: SelectorKey { selectors.last?.key ?? .universal }

    var ancestors: [any CSSSelector] {
        return zip(selectors, combinators).filter({ !$0.1.isSibling }).map({ $0.0 })
    }

    var siblings: [any CSSSelector] {
        return zip(selectors, combinators).filter({ $0.1.isSibling }).map({ $0.0 })
    }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        guard selectors.last!.matches(snapshot, index) else { return false }

        var position: Position = (step: selectors.count - 2, index: index)
        var fartherAncestor: Position? = nil
        var fartherSibling: Position? = nil
        while position.step >= 0 {
            let combinator: Combinator = combinators[position.step]
            let next: Int? = combinator.isSibling ? snapshot.previousElement(of: position.index) : snapshot.parent(of: position.index)
            guard let next: Int else {
                guard combinator.isSibling, let retry: Position = fartherAncestor else { return false }
                position = retry
                fartherSibling = nil
                continue
            }
            if selectors[position.step].matches(snapshot, next) {
                if !combinator.isSibling { fartherSibling = nil }
                if combinator == .descendant { fartherAncestor = (step: position.step, index: next) }
                if combinator == .laterSibling { fartherSibling = (step: position.step, index: next) }
                position = (step: position.step - 1, index: next)
                continue
            }
            switch combinator {
            case .descendant, .laterSibling:
                position.index = next
            case .child, .nextSibling:
                let sibling: Position? = combinator == .nextSibling ? fartherSibling : nil
                guard let retry: Position = sibling ?? fartherAncestor else { return false }
                position = retry
                if sibling == nil { fartherSibling = nil }
            }
        }
        return true
    }
}
