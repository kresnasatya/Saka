import Foundation

// MARK: - AccessibilityItem

struct AccessibilityItem: Sendable {
    let key: NodeKey
    let label: AccessibilityLabel
    let geometry: AccessibilityGeometry
    var children: [AccessibilityItem]

    func hitTest(x: CGFloat, y: CGFloat) -> NodeKey? {
        var result: NodeKey? = nil
        var newX: CGFloat = x
        var newY: CGFloat = y
        if let clip: FrameClip = geometry.clip {
            guard geometry.bounds.containsPoint(x, y) else { return nil }
            newX = x - geometry.bounds.left - clip.border
            newY = y - geometry.bounds.top - clip.border + clip.scroll
            result = key
        } else if geometry.bounds.containsPoint(x, y) {
            result = key
        }
        for child: AccessibilityItem in children {
            if let hit: NodeKey = child.hitTest(x: newX, y: newY) { result = hit }
        }
        return result
    }
}
