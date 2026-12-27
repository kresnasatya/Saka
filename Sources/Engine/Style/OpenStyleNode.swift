import Foundation

// MARK: - OpenStyleNode

struct OpenStyleNode {
    let node: DOMRef
    let pushedKeys: [SelectorKey]?
    let outerTree: NodeID?
    var children: StyleChildren
}

// MARK: - Helpers

struct StyleChildren {
    let nodes: [DOMRef]
    let force: Bool
    private var next: Int = 0

    init(nodes: [DOMRef], force: Bool) {
        self.nodes = nodes
        self.force = force
    }

    mutating func popNext() -> DOMRef? {
        guard next < nodes.count else { return nil }
        defer { next += 1 }
        return nodes[next]
    }
}
