import Foundation

// MARK: - OpenStyleNode

struct OpenStyleNode {
    let index: Int
    let pushedKeys: [SelectorKey]?
    let outerTree: NodeID?
    var children: StyleChildren
}

// MARK: - Helpers

struct StyleChildren {
    let nodes: [NodeID]
    let force: Bool
    private var next: Int = 0

    init(nodes: [NodeID], force: Bool) {
        self.nodes = nodes
        self.force = force
    }

    mutating func popNext() -> Int? {
        guard next < nodes.count else { return nil }
        defer { next += 1 }
        return nodes[next].index
    }
}
