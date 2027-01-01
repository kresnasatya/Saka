// MARK: - PaintNodeRef

struct PaintNodeRef {
    let id: NodeID
    let page: PaintDocument

    var style: StyleFields {
        _read { yield page.nodes.styles[id.index] }
    }

    var tag: String? { page.nodes.snapshot.nodes[id.index]?.content.tag }
    var attributes: [String: String] { page.nodes.snapshot.nodes[id.index]?.content.attributes ?? [:] }
    var text: String? { page.nodes.snapshot.nodes[id.index]?.content.text }
    var isElement: Bool { page.nodes.snapshot.isElement(id.index) }
    var isFocused: Bool { page.nodes.snapshot.nodes[id.index]?.state.interaction.isFocused ?? false }
    var isFocusVisible: Bool { page.nodes.snapshot.nodes[id.index]?.state.interaction.isFocusVisible ?? false }
    var isChecked: Bool { page.nodes.snapshot.nodes[id.index]?.state.isChecked ?? false }
    var isVisitedLink: Bool { page.marks.index.isVisited(id) }
    var usesForcedColors: Bool { style.unknownValue(forcedColorsAppliedKey) == "active" }
    var toggle: ToggleKind? { tag == "input" ? ToggleKind(inputType: attributes["type"]) : nil }

    var skipsContents: Bool {
        return isElement && style.computed.layout.skipsContents(tag: tag)
    }

    var inheritedStyleOwner: PaintNodeRef {
        return text == nil ? self : flatParent ?? self
    }

    func animates(_ property: StyleProperty) -> Bool {
        return page.marks.index.animations.animates(property, id)
    }

    // MARK: - Tree

    var parent: PaintNodeRef? {
        return page.nodes.snapshot.parent(of: id.index).map({ page.ref(NodeID(index: $0)) })
    }

    var flatParent: PaintNodeRef? {
        return page.nodes.snapshot.flatParent(of: id.index).map({ page.ref(NodeID(index: $0)) })
    }

    var children: [PaintNodeRef] {
        return page.nodes.snapshot.children(of: id.index).map({ page.ref($0) })
    }
}
