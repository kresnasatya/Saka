// MARK: - Accessibility tree traversal

@MainActor
func treeToList(_ node: AccessibilityNode) -> [AccessibilityNode] {
    var result: [AccessibilityNode] = [node]
    for child in node.children {
        result.append(contentsOf: treeToList(child))
    }
    return result
}
