import Foundation

// MARK: - ScrolledTree

struct ScrolledTree {
    let tree: LayoutTree
    let offsets: [NodeID: CGFloat]

    func scrollOffset(_ id: LayoutID) -> CGFloat {
        return tree.blockScrollOffset(id, in: offsets)
    }
}
