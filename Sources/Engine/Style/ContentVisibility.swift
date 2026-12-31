// MARK: - ContentVisibility

// CSS Containment 2 §4: Saka does not read "auto", so a page that asks for it is laid out in full.
enum ContentVisibility: String {
    case visible
    case hidden
}

// MARK: - Skipped contents

extension LayoutStyle {
    // CSS Containment 2 §3.1 and §4: only a box that can have size containment skips its contents.
    func skipsContents(tag: String?) -> Bool {
        guard contentVisibility == .hidden, let tag: String else { return false }
        if LayoutInputs.replacedTags.contains(tag) { return display != .none }
        switch display {
        case .block, .listItem, .grid, .flex, .tablePart(.caption): return true
        case .inlineBox(let inside): return inside != .table
        case .inline, .table, .tablePart, .none, .other: return false
        }
    }
}

extension DOMTree {
    func skipsContents(_ id: NodeID) -> Bool {
        return isElement(id) && self[style: id].computed.layout.skipsContents(tag: tag(of: id))
    }

    func isSkipped(_ id: NodeID) -> Bool {
        var current: NodeID? = flatParent(of: id)
        while let parent: NodeID = current {
            if skipsContents(parent) { return true }
            current = flatParent(of: parent)
        }
        return false
    }
}
