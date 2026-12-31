import Foundation

// MARK: - SceneDocument

@MainActor
struct SceneDocument {
    let dom: DOMTree
    var highlights: [LayoutID: [Rect]] = [:]
    var keptByTransforms: Set<LayoutID> = []
    var numbering: ListNumbering = ListNumbering()

    func ref(_ id: LayoutID, in tree: LayoutTree) -> DOMRef {
        return DOMRef(id: tree.domID(of: id), dom: dom)
    }
}
