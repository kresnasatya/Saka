// MARK: - NotSelector
// Selectors 4 §4.3: :not() matches an element that none of its arguments match.
// §15: it counts as its most specific argument.
struct NotSelector: CSSSelector {
    let rejected: [any CSSSelector]
    var priority: Int { rejected.map({ $0.priority }).max() ?? 0 }
    var hasSelectors: [HasSelector] { rejected.flatMap { $0.hasSelectors } }
    var key: SelectorKey { .universal }

    init?(rejecting selectors: [any CSSSelector]) {
        guard !selectors.isEmpty, selectors.allSatisfy(Self.isUnderstood) else { return nil }
        self.rejected = selectors
    }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        guard snapshot.node(index).content.tag != nil else { return false }
        return !rejected.contains(where: { $0.matches(snapshot, index) })
    }

    private static func isUnderstood(_ selector: any CSSSelector) -> Bool {
        switch selector {
        case let tag as TagSelector:
            return !tag.tag.isEmpty
        case let pseudoclass as PseudoclassSelector:
            return PseudoclassSelector.supported.contains(pseudoclass.pseudoclass) && isUnderstood(pseudoclass.base)
        case let sequence as SelectorSequence:
            return sequence.selectors.allSatisfy(isUnderstood)
        case let descendant as DescendantSelector:
            return descendant.selectors.allSatisfy(isUnderstood)
        case let list as IsSelector:
            return list.alternatives.allSatisfy(isUnderstood)
        case let has as HasSelector:
            return isUnderstood(has.inner)
        default:
            return true
        }
    }
}
