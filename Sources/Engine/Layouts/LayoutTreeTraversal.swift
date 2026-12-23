// MARK: - Layout tree traversal

@MainActor
func treeToList(_ tree: LayoutTree, _ root: LayoutID) -> [LayoutID] {
    var list: [LayoutID] = []
    var stack: [LayoutID] = [root]
    while let id = stack.popLast() {
        list.append(id)
        stack.append(contentsOf: tree.childrenIDs(of: id).reversed())
    }
    return list
}
