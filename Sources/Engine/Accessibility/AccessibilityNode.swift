import Foundation

@MainActor
class AccessibilityNode {
    let node: DOMRef
    weak var parent: AccessibilityNode?
    var children: [AccessibilityNode] = []
    var role: String = "none"
    var live: String = "off"
    var text: String = ""
    var bounds: Rect

    init(node: DOMRef, parent: AccessibilityNode? = nil, boxes: InlineBoxIndex? = nil) {
        self.node = node
        self.parent = parent
        self.bounds = AccessibilityNode.computeBounds(for: node, boxes: boxes)
        self.role = AccessibilityNode.computeRole(for: node)
        self.live = AccessibilityNode.computeLive(for: node)
        self.text = AccessibilityNode.computeText(for: node)
    }

    private static func computeBounds(for node: DOMRef, boxes: InlineBoxIndex?) -> Rect {
        guard let tree: LayoutTree = node.dom.layout?.tree else {
            return Rect(left: 0, top: 0, right: 0, bottom: 0)
        }

        if node.text != nil {
            var result: Rect? = nil
            for box in (boxes ?? InlineBoxIndex(tree)).boxes(of: node.id) {
                let r: Rect = Rect(
                    left: box.geometry.x,
                    top: box.geometry.y,
                    right: box.geometry.x + box.geometry.width,
                    bottom: box.geometry.y + box.text.font.linespace
                )
                result = result.map { union($0, r) } ?? r
            }
            if let r = result { return r }
        }

        guard let id: LayoutID = node.layoutID else {
            return Rect(left: 0, top: 0, right: 0, bottom: 0)
        }

        if tree.isText(id), let line: LayoutID = tree.parentID(of: id) {
            var result: Rect? = nil
            for box in tree.currentInlineBoxes(line) ?? []
            where box.dom == node.id {
                let r: Rect = Rect(
                    left: box.geometry.x,
                    top: box.geometry.y,
                    right: box.geometry.x + box.geometry.width,
                    bottom: box.geometry.y + box.text.font.linespace
                )
                result = result.map { union($0, r) } ?? r
            }
            if let r = result { return r }
        }
        return tree.absoluteBounds(id)
    }

    private static func union(_ a: Rect, _ b: Rect) -> Rect {
        Rect(
            left: min(a.left, b.left),
            top: min(a.top, b.top),
            right: max(a.right, b.right),
            bottom: max(a.bottom, b.bottom)
        )
    }

    private static func computeRole(for node: DOMRef) -> String {
        if node.text != nil { return "StaticText" }
        guard let el = node.element else { return "none" }
        switch el.tag {
        case "input":
            guard el.toggle != nil else { return "textbox" }
            return el.isChecked ? "checked" : "unchecked"
        case "textarea": return "textbox"
        case "a": return "link"
        case "button": return "button"
        case "html": return "document"
        case "iframe": return "iframe"
        case "canvas", "img":
            return "image"

        default:
            if el.attributes["tabindex"] != nil { return "focusable" }
            if el.attributes["role"] == "alert" { return "alert" }
            return "none"
        }
    }

    private static func computeLive(for node: DOMRef) -> String {
        guard let el = node.element else { return "off" }
        let live: String = el.attributes["aria-live"] ?? "off"
        if live == "assertive" || live == "polite" { return live }
        return "off"
    }

    private static func computeText(for node: DOMRef) -> String {
        if let text = node.text {
            return text.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let el = node.element else { return "" }
        if let label = el.attributes["aria-label"], !label.isEmpty { return label }
        if let alt = el.attributes["alt"], !alt.isEmpty { return alt }
        switch el.tag {
            case "canvas":
                let fallback: String = AccessibilityNode.descendantText(node)
                return fallback.isEmpty ? "Canvas" : fallback
            case "input":
                if el.toggle != nil {
                    return el.attributes["label"] ?? ""
                }
                return el.attributes["value"] ?? ""
            case "textarea": return node.dom.textAreaValue(of: node.id)
            default: return ""
        }
    }

    private static func descendantText(_ node: DOMRef) -> String {
        var parts: [String] = []
        for child in node.flatChildren {
            if let text = child.text {
                let trimmed: String = text.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { parts.append(trimmed) }
            } else {
                let nested: String = AccessibilityNode.descendantText(child)
                if !nested.isEmpty { parts.append(nested) }
            }
        }
        return parts.joined(separator: " ")
    }

    var announcement: String {
        guard text.isEmpty else { return text }
        return children.map(\.announcement).filter({ !$0.isEmpty }).joined(separator: " ")
    }

    // CSS Containment 2 §4: skipped contents are not there for the user.
    private static func shownChildren(of node: DOMRef) -> [DOMRef] {
        return node.dom.skipsContents(node.id) ? [] : node.flatChildren
    }

    func build() {
        build(with: node.dom.layout.map({ InlineBoxIndex($0.tree) }))
    }

    func build(with boxes: InlineBoxIndex?) {
        for childNode in Self.shownChildren(of: node) {
            buildInternal(childNode, boxes: boxes)
        }

        if node.layoutID == nil, let first = children.first {
            bounds = children.dropFirst().reduce(first.bounds) {
                AccessibilityNode.union($0, $1.bounds)
            }
        }
    }

    func buildInternal(_ childNode: DOMRef, boxes: InlineBoxIndex?) {
        if let text = childNode.text, text.text.allSatisfy({ $0.isWhitespace }) {
            return
        }
        if let el = childNode.element, el.tag == "style" || el.tag == "script" || el.tag == "noscript" {
            return
        }
        // CSS Display 3 §2.5: an element with display: none generates no boxes, nor do its descendants.
        if childNode.element?.style.computed.layout.display == LayoutStyle.Display.none { return }
        guard childNode.inheritedStyleOwner.style.computed.text.isVisible else {
            for grandchild in Self.shownChildren(of: childNode) { buildInternal(grandchild, boxes: boxes) }
            return
        }
        let child: AccessibilityNode
        if let el = childNode.element, el.tag == "iframe",
            let frame = el.frame, frame.loaded, childNode.layoutID != nil, !childNode.dom.skipsContents(childNode.id)
        {
            child = FrameAccessibilityNode(node: childNode, parent: self, boxes: boxes)
        } else {
            child = AccessibilityNode(node: childNode, parent: self, boxes: boxes)
        }
        if child.role != "none" || child.live != "off" {
            children.append(child)
            child.build(with: boxes)
        } else {
            for grandchild in Self.shownChildren(of: childNode) {
                buildInternal(grandchild, boxes: boxes)
            }
        }
    }

    func hitTest(x: CGFloat, y: CGFloat) -> AccessibilityNode? {
        var result: AccessibilityNode? = nil
        if bounds.containsPoint(x, y) { result = self }
        for child in children {
            if let hit = child.hitTest(x: x, y: y) { result = hit }
        }
        return result
    }

    var clip: FrameClip? { nil }

    func mapToParent(_ rect: inout Rect) {}

    func absoluteBounds() -> Rect {
        var rect: Rect = bounds
        var current: AccessibilityNode? = (self is FrameAccessibilityNode) ? parent : self
        while let node = current {
            node.mapToParent(&rect)
            current = node.parent
        }
        return rect
    }
}
