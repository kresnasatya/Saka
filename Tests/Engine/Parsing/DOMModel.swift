@testable import Engine

// MARK: - DOMModel

struct DOMModel {
    private(set) var children: [NodeID: [NodeID]]
    private(set) var parents: [NodeID: NodeID] = [:]
    var names: [NodeID: String] = [:]
    private(set) var resting: Set<NodeID> = []

    init(root: NodeID) {
        self.children = [root: []]
    }

    var nodes: [NodeID] { children.keys.sorted(by: { $0.raw < $1.raw }) }

    func contains(_ node: NodeID) -> Bool {
        return children[node] != nil
    }

    func isInside(_ node: NodeID, _ ancestor: NodeID) -> Bool {
        var current: NodeID? = node
        while let candidate: NodeID = current {
            if candidate == ancestor { return true }
            current = parents[candidate]
        }
        return false
    }

    func tree(from top: NodeID) -> [NodeID] {
        return [top] + (children[top] ?? []).flatMap({ tree(from: $0) })
    }

    // MARK: - Changes

    mutating func add(_ node: NodeID) {
        children[node] = []
    }

    // DOM §4.2.3: an edit that is not allowed changes nothing.
    mutating func insert(_ node: NodeID, into parent: NodeID, before reference: NodeID? = nil) {
        guard node != reference, !isInside(parent, node) else { return }
        guard reference.map({ parents[$0] == parent }) ?? true else { return }
        detach(node)
        var siblings: [NodeID] = children[parent] ?? []
        siblings.insert(node, at: reference.flatMap({ siblings.firstIndex(of: $0) }) ?? siblings.count)
        children[parent] = siblings
        parents[node] = parent
    }

    mutating func replaceChildren(of parent: NodeID, with nodes: [NodeID]) {
        for child: NodeID in children[parent] ?? [] { detach(child) }
        for node: NodeID in nodes where parents[node] != parent { insert(node, into: parent) }
    }

    mutating func detach(_ node: NodeID) {
        guard let parent: NodeID = parents.removeValue(forKey: node) else { return }
        children[parent]?.removeAll(where: { $0 == node })
    }

    mutating func reuseRested() {
        resting = []
    }

    mutating func release(keeping held: [NodeID], root: NodeID) -> Set<NodeID> {
        let kept: Set<NodeID> = Set(([root] + held).flatMap({ tree(from: top(of: $0)) }))
        let freed: Set<NodeID> = Set(children.keys).subtracting(kept)
        for node: NodeID in freed {
            children[node] = nil
            parents[node] = nil
            names[node] = nil
        }
        resting.formUnion(freed)
        return freed
    }

    private func top(of node: NodeID) -> NodeID {
        var current: NodeID = node
        while let parent: NodeID = parents[current] { current = parent }
        return current
    }
}
