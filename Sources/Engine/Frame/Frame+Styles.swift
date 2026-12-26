import Foundation

// MARK: - Frame styles

extension Frame {
    // CSSOM §9: the used size where there is a box, and the computed value otherwise. An element that
    // is not in the flat tree of the page has no values.
    func resolvedStyle(_ name: String, of node: NodeID) -> String {
        guard isInFlatTree(node) else { return "" }
        settleLayout()
        let fields: StyleFields = dom.style(of: node)
        switch name {
        case "cursor": return cursorText(of: node)
        case "pointer-events": return PointerEvents.used(by: node, in: dom).rawValue
        case "width", "height": return usedSize(name, of: node) ?? StyleText.value(name, in: fields.computed) ?? ""
        case "background-image":
            return fields.computed.visual.background.image.map({ "url(\"\(baseURL.resolve($0).toString())\")" }) ?? "none"
        case _ where CustomProperties.isCustom(name): return fields.customProperties.values[name] ?? ""
        default: return StyleText.value(name, in: fields.computed) ?? StyleText.shorthand(name, { StyleText.value($0, in: fields.computed) }) ?? ""
        }
    }

    private func isInFlatTree(_ node: NodeID) -> Bool {
        guard dom.isConnected(node) else { return false }
        var current: NodeID = node
        while let parent: NodeID = dom.flatParent(of: current) {
            guard dom.flatChildren(of: parent).contains(current) else { return false }
            current = parent
        }
        return true
    }

    private func usedSize(_ name: String, of node: NodeID) -> String? {
        guard let tree: LayoutTree = document, let id: LayoutID = tree.primaryLayout(for: node), !tree.isText(id), !tree.isLine(id) else { return nil }
        let box: BoxStyle = dom.style(of: node).computed.box
        let edges: EdgeInsets = box.size.boxSizing == .borderBox ? box.paddingAndBorder : EdgeInsets(top: 0, right: 0, bottom: 0, left: 0)
        return StyleText.px(name == "width" ? tree.width(id) + edges.left + edges.right : tree.height(id) + edges.top + edges.bottom)
    }

    private func cursorText(of node: NodeID) -> String {
        var chain: [NodeID] = []
        var current: NodeID? = node
        while let id: NodeID = current {
            chain.append(id)
            current = dom.flatParent(of: id)
        }
        return String(describing: CursorKind.inherited(along: chain, in: dom))
    }

    func changeInlineStyle(of node: NodeID, _ change: (inout InlineStyle) -> Void) {
        guard let element: ElementRef = dom.ref(node).element else { return }
        let old: String = element.attributes["style"] ?? ""
        var style: InlineStyle = InlineStyle(old)
        let before: String = style.text
        change(&style)
        guard style.text != before else { return }
        dom.setAttribute("style", style.text, of: node)
        noteStyleInvalidation("style.invalidate.js.style")
        setNeedsStyleSubtree(element.ref)
    }
}
