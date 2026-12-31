// MARK: - RelationRules
// Selectors 4 §14.3 and §14.4: what an element looks like can depend on the elements before it.
// §4.5: it can also depend on what an element around it holds.
struct RelationRules {
    private var anchors: [any CSSSelector] = []
    private var reach: Int = 0
    private var holders: [any CSSSelector] = []
    let readValidity: Bool

    var isEmpty: Bool { reach == 0 && holders.isEmpty }

    init(_ selectors: [any CSSSelector]) {
        readValidity = selectors.contains(where: { $0.readsValidity })
        for selector: any CSSSelector in selectors {
            reach = max(reach, collect(selector))
        }
    }

    func affected(from before: StyleSnapshot, to after: StyleSnapshot) -> [NodeID] {
        var moved: Set<Int> = []
        var changed: Set<Int> = []
        var parents: Set<Int> = []
        var affected: [NodeID] = []
        for index: Int in before.nodes.indices {
            guard let old: StyleNode = before.nodes[index], let new: StyleNode = after.nodes[index], new.content.tag != nil else { continue }
            if old.state.satisfiedHas != new.state.satisfiedHas, holders.contains(where: { $0.matches(before, index) != $0.matches(after, index) }) {
                affected.append(new.identity.id)
            }
            guard let parent: NodeID = new.identity.parent, parent == old.identity.parent else { continue }
            if old.previousElement != new.previousElement {
                moved.insert(index)
                parents.insert(parent.index)
            }
            let isEdited: Bool = old.state != new.state || old.content.attributes != new.content.attributes
            if isEdited, anchors.contains(where: { $0.matches(before, index) != $0.matches(after, index) }) {
                changed.insert(index)
                parents.insert(parent.index)
            }
        }

        for parent: Int in parents {
            var remaining: Int = 0
            for id: NodeID in after.children(of: parent) where after.node(id.index).content.tag != nil {
                let child: Int = id.index
                if moved.contains(child) { remaining = reach }
                if remaining > 0 {
                    affected.append(id)
                    remaining -= 1
                }
                if changed.contains(child) { remaining = reach }
            }
        }
        return affected
    }

    private mutating func collect(_ selector: any CSSSelector) -> Int {
        var inner: [any CSSSelector] = []
        var distance: Int = 0
        switch selector {
        case let complex as ComplexSelector:
            inner = complex.selectors
            anchors += complex.siblings
            holders += complex.ancestors.filter({ !$0.hasSelectors.isEmpty })
            distance = complex.combinators.contains(.laterSibling) ? .max : complex.combinators.count(where: { $0 == .nextSibling })
        case let sequence as SelectorSequence: inner = sequence.selectors
        case let list as IsSelector: inner = list.alternatives
        case let negation as NotSelector: inner = negation.rejected
        case let pseudoclass as PseudoclassSelector: inner = [pseudoclass.base]
        case let wrapped as OriginSelector: inner = [wrapped.base]
        default: break
        }
        for selector: any CSSSelector in inner {
            let (sum, overflows): (Int, Bool) = distance.addingReportingOverflow(collect(selector))
            distance = overflows ? .max : sum
        }
        return distance
    }
}
