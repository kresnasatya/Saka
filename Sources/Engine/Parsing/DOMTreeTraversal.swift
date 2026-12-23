// MARK: - DOM tree traversal

@MainActor
func treeToList(_ node: DOMRef) -> [DOMRef] {
    var result: [DOMRef] = [node]
    for child in node.children {
        result.append(contentsOf: treeToList(child))
    }
    return result
}
