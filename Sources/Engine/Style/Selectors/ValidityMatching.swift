// MARK: - Validity in selectors

extension CSSSelector {
    var readsValidity: Bool {
        switch self {
        case let pseudoclass as PseudoclassSelector: return ["valid", "invalid"].contains(pseudoclass.pseudoclass) || pseudoclass.base.readsValidity
        case let complex as ComplexSelector: return complex.selectors.contains(where: { $0.readsValidity })
        case let sequence as SelectorSequence: return sequence.selectors.contains(where: { $0.readsValidity })
        case let list as IsSelector: return list.alternatives.contains(where: { $0.readsValidity })
        case let negation as NotSelector: return negation.rejected.contains(where: { $0.readsValidity })
        case let wrapped as OriginSelector: return wrapped.base.readsValidity
        case let host as HostSelector: return host.argument?.readsValidity ?? false
        case let has as HasSelector: return has.inner.readsValidity
        default: return false
        }
    }
}

@MainActor
func precomputeValidity(in dom: DOMTree) {
    let found: [NodeID: Bool] = dom.shownValidity()
    dom.forEachNode({ (id: NodeID) -> Void in
        guard dom.flags(of: id).isValid != found[id] else { return }
        dom.setValidity(found[id], of: id)
        StyleInvalidation.markSubtreeAndAncestors(dom.ref(id))
    })
}

@MainActor
func fillValidity(_ snapshot: inout StyleSnapshot, from dom: DOMTree) {
    let found: [NodeID: Bool] = dom.shownValidity()
    for index: Int in snapshot.nodes.indices {
        let isValid: Bool? = snapshot.nodes[index].flatMap({ found[$0.identity.id] })
        snapshot.nodes[index]?.state.isValid = isValid
    }
}
