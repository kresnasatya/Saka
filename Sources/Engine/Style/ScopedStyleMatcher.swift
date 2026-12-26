import Foundation

struct ScopedStyleMatcher {
    private static let indexedThreshold: Int = 8

    private let selectors: [any CSSSelector]
    private let buckets: SelectorBuckets?

    init(selectors: [any CSSSelector]) {
        self.selectors = selectors
        guard selectors.count > Self.indexedThreshold else {
            self.buckets = nil
            return
        }
        self.buckets = SelectorBuckets(selectors.map({ $0.key }))
    }

    func directMatches(in snapshot: StyleSnapshot) -> Set<NodeID> {
        return directMatches(under: snapshot.root, in: snapshot)
    }

    func directMatches(under root: Int, in snapshot: StyleSnapshot) -> Set<NodeID> {
        var matches: Set<NodeID> = []
        collect(from: root, snapshot: snapshot, into: &matches)
        if let host: Int = snapshot.host(of: root), selectors.contains(where: { $0.matches(snapshot, root) }) {
            matches.insert(snapshot.node(host).identity.id)
        }
        return matches
    }

    private func collect(
        from index: Int,
        snapshot: StyleSnapshot,
        into matches: inout Set<NodeID>
    ) {
        guard let node: StyleNode = snapshot.nodes[index] else { return }
        if node.content.tag != nil,
            matchesAny(content: node.content, snapshot: snapshot, index: index)
        {
            matches.insert(node.identity.id)
        }
        for child in node.identity.children {
            collect(from: child, snapshot: snapshot, into: &matches)
        }
    }

    private func matchesAny(
        content: StyleContent,
        snapshot: StyleSnapshot,
        index: Int
    ) -> Bool {
        guard let buckets: SelectorBuckets = buckets else {
            for selector in selectors where selector.matches(snapshot, index) {
                return true
            }
            return false
        }
        return matchesIndexed(
            content: content,
            snapshot: snapshot,
            index: index,
            buckets: buckets
        )
    }

    private func matchesIndexed(
        content: StyleContent,
        snapshot: StyleSnapshot,
        index: Int,
        buckets: SelectorBuckets
    ) -> Bool {
        for ruleIndex in buckets.universal
        where selectors[ruleIndex].matches(snapshot, index) {
            return true
        }
        if let tag: String = content.tag {
            for ruleIndex in buckets.byTag[tag] ?? []
            where selectors[ruleIndex].matches(snapshot, index) {
                return true
            }
        }
        if let id: String = content.attributes["id"] {
            for ruleIndex in buckets.byID[id] ?? []
            where selectors[ruleIndex].matches(snapshot, index) {
                return true
            }
        }
        let classes: [Substring] = content.attributes["class"]?.split(separator: " ") ?? []
        for name in classes {
            for ruleIndex in buckets.byClass[String(name)] ?? []
            where selectors[ruleIndex].matches(snapshot, index) {
                return true
            }
        }
        return false
    }
}
