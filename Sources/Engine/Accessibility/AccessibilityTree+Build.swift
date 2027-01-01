import Foundation

// MARK: - Building the values

extension AccessibilityTree {
    @MainActor
    init(_ node: AccessibilityNode, focus: NodeKey?, documents: Set<DocumentID>) {
        self.root = Self.item(of: node)
        self.entries = Self.entries(of: root, within: [])
        self.focus = focus
        self.documents = documents
    }

    @MainActor
    private static func item(of node: AccessibilityNode) -> AccessibilityItem {
        return AccessibilityItem(
            key: node.node.key,
            label: AccessibilityLabel(role: node.role, live: node.live, text: node.text, announcement: node.announcement),
            geometry: AccessibilityGeometry(bounds: node.bounds, clip: node.clip),
            children: node.children.map({ item(of: $0) })
        )
    }

    // A rectangle inside an iframe is moved by the scroll of the frame and cut by its box, frame by frame outwards.
    private static func entries(of item: AccessibilityItem, within frames: [AccessibilityGeometry]) -> [AccessibilityEntry] {
        var rect: Rect = item.geometry.bounds
        for frame: AccessibilityGeometry in frames {
            guard let clip: FrameClip = frame.clip else { continue }
            let bounds: Rect = frame.bounds
            rect = Rect(
                left: rect.left + bounds.left, top: rect.top + bounds.top - clip.scroll,
                right: rect.right + bounds.left, bottom: rect.bottom + bounds.top - clip.scroll
            ).intersect(bounds)
        }
        var result: [AccessibilityEntry] = [AccessibilityEntry(key: item.key, label: item.label, bounds: rect)]
        let inner: [AccessibilityGeometry] = item.geometry.clip == nil ? frames : [item.geometry] + frames
        for child: AccessibilityItem in item.children { result += entries(of: child, within: inner) }
        return result
    }
}
