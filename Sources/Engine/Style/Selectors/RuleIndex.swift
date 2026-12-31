import Foundation

struct RuleIndex {
    typealias Rule = (MediaQuery?, any CSSSelector, [String: String])

    let orderedRules: [Rule]
    let pointerAncestorSelectors: [any CSSSelector]
    var pointerStylesDescendants: Bool { !pointerAncestorSelectors.isEmpty }
    let styles: StyleCache
    private let lookup: RuleLookup
    var universalRuleCount: Int { lookup.buckets.universal.count }
    var hostRules: [Int] { orderedRules.indices.filter({ orderedRules[$0].1.key == .host }) }

    init(rules: [Rule], cachedStyles: Int = StyleCache.defaultLimit) {
        var descendantRequirements: [Int: Set<SelectorKey>] = [:]
        for (index, rule) in rules.enumerated() {
            let requirements: Set<SelectorKey> = ancestorRequirements(rule.1)
            if !requirements.isEmpty { descendantRequirements[index] = requirements }
        }
        self.orderedRules = rules
        self.pointerAncestorSelectors = rules.map(\.1).filter(selectorPointsAtAncestor)
        self.styles = StyleCache(limit: cachedStyles)
        self.lookup = RuleLookup(buckets: SelectorBuckets(rules.map({ $0.1.key })), descendantRequirements: descendantRequirements)
    }

    func candidateIndices(
        for snapshot: StyleSnapshot,
        index nodeIndex: Int,
        ancestorKeys: AncestorSelectorKeys
    ) -> [Int] {
        let content: StyleContent = snapshot.node(nodeIndex).content
        let buckets: SelectorBuckets = lookup.buckets
        var result: [Int] = []
        result.reserveCapacity(8)
        for index in buckets.universal where requirementsMet(index, ancestorKeys) {
            result.append(index)
        }
        if let tag = content.tag {
            for index in buckets.byTag[tag] ?? [] where requirementsMet(index, ancestorKeys) {
                result.append(index)
            }
        }
        if let id = content.attributes["id"] {
            for index in buckets.byID[id] ?? [] where requirementsMet(index, ancestorKeys) {
                result.append(index)
            }
        }
        for cls in content.attributes["class"]?.classNames ?? [] {
            for index in buckets.byClass[String(cls)] ?? [] where requirementsMet(index, ancestorKeys) {
                result.append(index)
            }
        }
        result.sort()
        var unique: [Int] = []
        unique.reserveCapacity(result.count)
        for index in result where unique.last != index { unique.append(index) }
        return unique
    }

    private func requirementsMet(_ index: Int, _ ancestorKeys: AncestorSelectorKeys) -> Bool {
        guard let required = lookup.descendantRequirements[index] else { return true }
        for key in required where !ancestorKeys.contains(key) { return false }
        return true
    }
}

// MARK: - RuleLookup

private struct RuleLookup {
    let buckets: SelectorBuckets
    let descendantRequirements: [Int: Set<SelectorKey>]
}

private func ancestorRequirements(_ selector: any CSSSelector) -> Set<SelectorKey> {
    if let complex = selector as? ComplexSelector {
        return complex.ancestors.reduce(into: []) {
            $0.formUnion(necessaryKeys($1))
        }
    }
    if let wrapped = selector as? OriginSelector {
        return ancestorRequirements(wrapped.base)
    }
    return []
}

private func necessaryKeys(_ selector: any CSSSelector) -> Set<SelectorKey> {
    switch selector {
        case let tag as TagSelector: return [.tag(tag.tag)]
        case let cls as ClassSelector: return [.className(cls.cls)]
        case let id as IDSelector: return [.id(id.id)]
        case let seq as SelectorSequence:
            return seq.selectors.reduce(into: [], { $0.formUnion(necessaryKeys($1)) })
        case let pseudoclass as PseudoclassSelector: return necessaryKeys(pseudoclass.base)
        case let wrapped as OriginSelector: return necessaryKeys(wrapped.base)
        default: return []
    }
}

private func selectorPointsAtAncestor(_ selector: any CSSSelector) -> Bool {
    if let complex = selector as? ComplexSelector {
        return complex.ancestors.contains(where: selectorContainsPointerState)
    }
    if let wrapped = selector as? OriginSelector {
        return selectorPointsAtAncestor(wrapped.base)
    }
    if let has = selector as? HasSelector {
        return selectorPointsAtAncestor(has.inner)
    }
    return false
}

private func selectorContainsPointerState(_ selector: any CSSSelector) -> Bool {
    switch selector {
    case let pseudo as PseudoclassSelector:
        return ["active", "hover"].contains(pseudo.pseudoclass) || selectorContainsPointerState(pseudo.base)
    case let sequence as SelectorSequence:
        return sequence.selectors.contains(where: selectorContainsPointerState)
    case let complex as ComplexSelector:
        return complex.selectors.contains(where: selectorContainsPointerState)
    case let wrapped as OriginSelector:
        return selectorContainsPointerState(wrapped.base)
    case let has as HasSelector:
        return selectorContainsPointerState(has.inner)
    case let host as HostSelector:
        return host.argument.map(selectorContainsPointerState) ?? false
    case let list as IsSelector:
        return list.alternatives.contains(where: selectorContainsPointerState)
    case let negation as NotSelector:
        return negation.rejected.contains(where: selectorContainsPointerState)
    default:
        return false
    }
}
