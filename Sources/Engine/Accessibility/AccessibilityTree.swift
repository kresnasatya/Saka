import Foundation

// MARK: - AccessibilityTree

// What the window knows of a page for speech: values only, built on the page thread.
struct AccessibilityTree: Sendable {
    let root: AccessibilityItem
    let entries: [AccessibilityEntry]
    let focus: NodeKey?
    let documents: Set<DocumentID>

    func entry(_ key: NodeKey) -> AccessibilityEntry? {
        return entries.first(where: { $0.key == key })
    }

    func hitTest(x: CGFloat, y: CGFloat) -> AccessibilityEntry? {
        return root.hitTest(x: x, y: y).flatMap({ entry($0) })
    }
}
