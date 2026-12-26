// MARK: - DOM tree traversal

@MainActor
func treeToList(_ node: DOMRef) -> [DOMRef] {
    var result: [DOMRef] = [node]
    for child in node.children {
        result.append(contentsOf: treeToList(child))
    }
    return result
}

@MainActor
func flatTreeToList(_ node: DOMRef) -> [DOMRef] {
    return [node] + node.flatChildren.flatMap({ flatTreeToList($0) })
}

// DOM §4.8 "shadow-including tree order"
@MainActor
func shadowIncludingTree(_ node: DOMRef) -> [DOMRef] {
    var result: [DOMRef] = []
    appendShadowIncludingTree(node, to: &result)
    return result
}

@MainActor
private func appendShadowIncludingTree(_ node: DOMRef, to result: inout [DOMRef]) {
    result.append(node)
    if let root: DOMRef = node.shadowRoot { appendShadowIncludingTree(root, to: &result) }
    for child: DOMRef in node.children { appendShadowIncludingTree(child, to: &result) }
}
