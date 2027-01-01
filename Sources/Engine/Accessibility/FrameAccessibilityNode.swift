import Foundation

// MARK: - FrameAccessibilityNode
@MainActor
final class FrameAccessibilityNode: AccessibilityNode {
    private var frame: Frame? { node.element?.frame }
    private var border: CGFloat {
        guard let tree: LayoutTree = node.dom.layout?.tree,
            let id: LayoutID = node.layoutID
        else { return 1 }
        return tree.zoom(id)
    }

    override var clip: FrameClip? { FrameClip(scroll: frame?.scroll ?? 0, border: border) }

    override func build(with boxes: InlineBoxIndex?) {
        guard let frame, frame.loaded else { return }
        buildInternal(frame.nodes, boxes: frame.dom.layout.map({ InlineBoxIndex($0.tree) }))
    }

    override func hitTest(x: CGFloat, y: CGFloat) -> AccessibilityNode? {
        guard bounds.containsPoint(x, y) else { return nil }
        let newX: CGFloat = x - bounds.left - border
        let newY: CGFloat = y - bounds.top - border + (frame?.scroll ?? 0)
        var result: AccessibilityNode? = self
        for child in children {
            if let hit = child.hitTest(x: newX, y: newY) { result = hit }
        }
        return result
    }

    override func mapToParent(_ rect: inout Rect) {
        let scroll: CGFloat = frame?.scroll ?? 0
        rect = Rect(
            left: rect.left + bounds.left,
            top: rect.top + bounds.top - scroll,
            right: rect.right + bounds.left,
            bottom: rect.bottom + bounds.top - scroll
        )
        rect = rect.intersect(bounds)
    }
}
