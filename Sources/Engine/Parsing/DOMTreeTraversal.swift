// MARK: - DOM tree traversal

@MainActor
func treeToList(_ node: DOMRef) -> [DOMRef] {
    return preorder(from: node, { $0.children })
}

@MainActor
func flatTreeToList(_ node: DOMRef) -> [DOMRef] {
    return preorder(from: node, { $0.flatChildren })
}

// DOM §4.8 "shadow-including tree order"
@MainActor
func shadowIncludingTree(_ node: DOMRef) -> [DOMRef] {
    return preorder(from: node, { (node: DOMRef) -> [DOMRef] in
        guard let root: DOMRef = node.shadowRoot else { return node.children }
        return [root] + node.children
    })
}

@MainActor
private func preorder(from root: DOMRef, _ children: (DOMRef) -> [DOMRef]) -> [DOMRef] {
    var result: [DOMRef] = []
    var pending: [DOMRef] = [root]
    while let node: DOMRef = pending.popLast() {
        result.append(node)
        pending.append(contentsOf: children(node).reversed())
    }
    return result
}
