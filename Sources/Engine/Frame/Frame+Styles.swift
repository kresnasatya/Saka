import Foundation

// MARK: - Frame styles

extension Frame {
    // CSSOM §9: the used size where there is a box, and the computed value otherwise. An element that
    // is not in the flat tree of the page has no values.
    func resolvedStyle(_ name: String, of node: NodeID) -> String {
        guard isInFlatTree(node) else { return "" }
        settleLayout()
        let fields: StyleFields = dom[style: node]
        switch name {
        case "cursor": return cursorText(of: node)
        case "pointer-events": return PointerEvents.used(by: node, in: dom).rawValue
        case "width", "height": return usedSize(name, of: node) ?? StyleText.value(name, in: fields.computed) ?? ""
        case "min-width", "min-height": return minimumSize(name, of: node)
        case "margin-top", "margin-right", "margin-bottom", "margin-left": return usedMargin(name, of: node) ?? StyleText.value(name, in: styleInLayout(of: node)) ?? ""
        case "margin": return StyleText.shorthand(name, { usedMargin($0, of: node) ?? StyleText.value($0, in: styleInLayout(of: node)) }) ?? ""
        case "padding-top", "padding-right", "padding-bottom", "padding-left": return StyleText.value(name, in: styleInLayout(of: node)) ?? ""
        case "padding": return StyleText.shorthand(name, { StyleText.value($0, in: styleInLayout(of: node)) }) ?? ""
        case "background-image":
            return fields.computed.visual.background.image.map({ "url(\"\(baseURL.resolve($0).toString())\")" }) ?? "none"
        case _ where CustomProperties.isCustom(name): return fields.customProperties.values[name] ?? ""
        default: return StyleText.value(name, in: fields.computed) ?? StyleText.shorthand(name, { StyleText.value($0, in: fields.computed) }) ?? ""
        }
    }

    // CSSOM §9: with the used margins and padding where there is a box.
    func styleInLayout(of node: NodeID) -> ComputedStyle {
        let computed: ComputedStyle = dom[style: node].computed
        guard computed.box.spacing.hasPercentages, boundingRect(of: node) != nil else { return computed }
        return document?.inputs.input(node)?.style.computed ?? computed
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
        let box: BoxStyle = styleInLayout(of: node).box
        let edges: EdgeInsets = box.size.boxSizing == .borderBox ? box.paddingAndBorder : EdgeInsets(top: 0, right: 0, bottom: 0, left: 0)
        return StyleText.px(name == "width" ? tree.width(id) + edges.left + edges.right : tree.height(id) + edges.top + edges.bottom)
    }

    // CSS Sizing 3 §3.2: "auto" is given back as zero, except for the items of a grid or a flex box.
    private func minimumSize(_ name: String, of node: NodeID) -> String {
        let value: String = StyleText.value(name, in: dom[style: node].computed) ?? ""
        guard value == "auto" else { return value }
        let parent: LayoutStyle.Display? = dom.flatParent(of: node).map({ dom[style: $0].computed.layout.display })
        return parent?.inner == .grid || parent?.inner == .flex ? value : StyleText.px(0)
    }

    private func usedMargin(_ name: String, of node: NodeID) -> String? {
        let autoMargins: AutoMargins = dom[style: node].computed.box.spacing.autoMargins
        let sides: [String: AutoMargins] = ["margin-top": .top, "margin-right": .right, "margin-bottom": .bottom, "margin-left": .left]
        guard let side: AutoMargins = sides[name], autoMargins.contains(side), let tree: LayoutTree = document, let id: LayoutID = tree.primaryLayout(for: node) else { return nil }
        return StyleText.px(tree.usedAutoMargin(id, side))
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
