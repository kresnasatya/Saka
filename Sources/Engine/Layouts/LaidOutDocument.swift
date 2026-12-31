import Foundation

// MARK: - LaidOutDocument

@MainActor
struct LaidOutDocument {
    let dom: DOMTree
    let tree: LayoutTree

    func domRef(_ id: LayoutID) -> DOMRef {
        return DOMRef(id: tree.domID(of: id), dom: dom)
    }

    func scrollOffset(_ id: LayoutID) -> CGFloat {
        return tree.blockScrollOffset(id, in: dom)
    }
}
