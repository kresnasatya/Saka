func isDescendantRule(_ selector: any CSSSelector) -> Bool {
    if selector is ComplexSelector { return true }
    if let wrapped = selector as? OriginSelector {
        return isDescendantRule(wrapped.base)
    }
    if let pseudoclass = selector as? PseudoclassSelector {
        return isDescendantRule(pseudoclass.base)
    }
    return false
}

@MainActor
func precomputeHas(node: DOMRef, selectors allHasSelectors: [HasSelector]) {
    guard !allHasSelectors.isEmpty else { return }

    var snapshot: StyleSnapshot = StyleSnapshotBuilder.build(root: node)
    fillHas(&snapshot, selectors: allHasSelectors)
    writeBack(&snapshot, into: node)
}

func fillHas(_ snapshot: inout StyleSnapshot, selectors: [HasSelector]) {
    for index in snapshot.nodes.indices {
        snapshot.nodes[index]?.state.satisfiedHas = []
    }
    var order: [Int] = []
    snapshot.preorder(from: snapshot.root, into: &order)
    for index in order.reversed() {
        for selector in selectors {
            guard !selector.combinator.isSibling else {
                fillSiblingHas(&snapshot, selector: selector, parent: index)
                continue
            }
            for child: Int in snapshot.children(of: index).lazy.map({ $0.index }) {
                let matched: Bool = selector.inner.matches(snapshot, child)
                    || (selector.combinator == .descendant && snapshot.node(child).state.satisfiedHas.contains(selector.id))
                if matched {
                    snapshot.nodes[index]?.state.satisfiedHas.insert(selector.id)
                    break
                }
            }
        }
    }
}

private func fillSiblingHas(_ snapshot: inout StyleSnapshot, selector: HasSelector, parent: Int) {
    var isSatisfied: Bool = false
    for child: Int in snapshot.children(of: parent).reversed().lazy.map({ $0.index }) where snapshot.node(child).content.tag != nil {
        if isSatisfied { snapshot.nodes[child]?.state.satisfiedHas.insert(selector.id) }
        if isSatisfied && selector.combinator == .laterSibling { continue }
        isSatisfied = selector.inner.matches(snapshot, child)
    }
}

@MainActor
private func writeBack(_ snapshot: inout StyleSnapshot, into root: DOMRef) {
    for node in shadowIncludingTree(root) {
        guard let index: Int = snapshot.index(of: node.id) else { continue }
        let satisfied: Set<Int> = snapshot.node(index).state.satisfiedHas
        guard node.satisfiedHas != satisfied else { continue }
        node.dom.setSatisfiedHas(satisfied, of: node.id)
        StyleInvalidation.markNode(node)
    }
}
