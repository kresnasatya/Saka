// MARK: - TreeRules

// CSS Shadow 1 §3.2.1: the rules of one tree do not reach into another. The browser's own reach all.
struct TreeRules {
    let document: RuleIndex
    let userAgent: RuleIndex
    let shadows: [NodeID: RuleIndex]

    func declarations(
        for subject: StyleSubject,
        _ snapshot: StyleSnapshot,
        ancestorKeys: AncestorSelectorKeys,
        media: MediaFeatures
    ) -> [[String: String]] {
        var found: [(rank: Int, body: [String: String])] = []
        if let tree: NodeID = subject.tree {
            collect(from: userAgent, at: subject.index, isInner: false)
            shadows[tree].map({ collect(from: $0, at: subject.index, isInner: false) })
        } else {
            collect(from: document, at: subject.index, isInner: false)
        }
        if let inner: NodeID = subject.shadowRoot, let rules: RuleIndex = shadows[inner], let index: Int = snapshot.index(of: inner) {
            collect(from: rules, at: index, isInner: true)
        }
        return found.enumerated()
            .sorted(by: { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) })
            .map({ $0.element.body })

        func collect(from rules: RuleIndex, at index: Int, isInner: Bool) {
            let candidates: [Int] = isInner
                ? rules.hostRules
                : rules.candidateIndices(for: snapshot, index: index, ancestorKeys: ancestorKeys)
            for candidate: Int in candidates {
                let (condition, selector, body): RuleIndex.Rule = rules.orderedRules[candidate]
                guard media.matches(condition), selector.matches(snapshot, index) else { continue }
                found.append((rank: Self.rank(of: selector, isInner: isInner), body: body))
            }
        }
    }

    // CSS Cascade 5 §6.1: after origin and importance comes the context. The outer tree wins for
    // normal rules, and the inner tree for important ones.
    private static func rank(of selector: any CSSSelector, isInner: Bool) -> Int {
        let precedence: Int = (selector as? OriginSelector)?.precedence ?? OriginSelector.normalAuthor
        switch precedence {
        case 0: return 0
        case OriginSelector.normalAuthor: return isInner ? 1 : 2
        case 2: return isInner ? 4 : 3
        default: return 5
        }
    }
}

// MARK: - StyleSubject

struct StyleSubject {
    let index: Int
    let tree: NodeID?
    let shadowRoot: NodeID?
}
