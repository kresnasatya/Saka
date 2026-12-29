import Foundation

// MARK: - OpenBlock

struct OpenBlock {
    let id: LayoutID
    let childrenSpan: ProfileSpan
    private var children: [LayoutID]
    private var next: Int = 0

    init(id: LayoutID, children: [LayoutID], childrenSpan: ProfileSpan) {
        self.id = id
        self.children = children
        self.childrenSpan = childrenSpan
    }

    mutating func insertNext(_ blocks: [LayoutID]) {
        if !blocks.isEmpty { children.insert(contentsOf: blocks, at: next) }
    }

    mutating func popNext() -> LayoutID? {
        guard next < children.count else { return nil }
        defer { next += 1 }
        return children[next]
    }
}
