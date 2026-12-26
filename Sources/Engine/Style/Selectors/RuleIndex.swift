import Foundation

struct RuleIndex {
    typealias Rule = (MediaQuery?, any CSSSelector, [String: String])

    let orderedRules: [Rule]
    let hoverAncestorSelectors: [any CSSSelector]
    var hoverStylesDescendants: Bool { !hoverAncestorSelectors.isEmpty }
    private let buckets: SelectorBuckets
    var universalRuleCount: Int { buckets.universal.count }
    var hostRules: [Int] { orderedRules.indices.filter({ orderedRules[$0].1.key == .host }) }
    private let descendantRequirements: [Int: Set<SelectorKey>]

    init(rules: [Rule]) {
        var descendantRequirements: [Int: Set<SelectorKey>] = [:]
        for (index, rule) in rules.enumerated() {
            let requirements: Set<SelectorKey> = ancestorRequirements(rule.1)
            if !requirements.isEmpty { descendantRequirements[index] = requirements }
        }
        self.orderedRules = rules
        self.hoverAncestorSelectors = rules.map(\.1).filter(selectorHoversAncestor)
        self.buckets = SelectorBuckets(rules.map({ $0.1.key }))
        self.descendantRequirements = descendantRequirements
    }

    func candidateIndices(
        for snapshot: StyleSnapshot,
        index nodeIndex: Int,
        ancestorKeys: AncestorSelectorKeys
    ) -> [Int] {
        let content: StyleContent = snapshot.node(nodeIndex).content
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
        for cls in content.attributes["class"]?.split(separator: " ") ?? [] {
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
        guard let required = descendantRequirements[index] else { return true }
        for key in required where !ancestorKeys.contains(key) { return false }
        return true
    }
}

private func ancestorRequirements(_ selector: any CSSSelector) -> Set<SelectorKey> {
    if let descendant = selector as? DescendantSelector {
        return descendant.selectors.dropLast().reduce(into: []) {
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

private func selectorHoversAncestor(_ selector: any CSSSelector) -> Bool {
    if let descendant = selector as? DescendantSelector {
        return descendant.selectors.dropLast().contains(where: selectorContainsHover)
    }
    if let wrapped = selector as? OriginSelector {
        return selectorHoversAncestor(wrapped.base)
    }
    if let has = selector as? HasSelector {
        return selectorHoversAncestor(has.inner)
    }
    return false
}

private func selectorContainsHover(_ selector: any CSSSelector) -> Bool {
    switch selector {
    case let pseudo as PseudoclassSelector:
        return pseudo.pseudoclass == "hover" || selectorContainsHover(pseudo.base)
    case let sequence as SelectorSequence:
        return sequence.selectors.contains(where: selectorContainsHover)
    case let descendant as DescendantSelector:
        return descendant.selectors.contains(where: selectorContainsHover)
    case let wrapped as OriginSelector:
        return selectorContainsHover(wrapped.base)
    case let has as HasSelector:
        return selectorContainsHover(has.inner)
    case let host as HostSelector:
        return host.argument.map(selectorContainsHover) ?? false
    case let negation as NotSelector:
        return negation.rejected.contains(where: selectorContainsHover)
    default:
        return false
    }
}
