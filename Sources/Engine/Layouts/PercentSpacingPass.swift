import Foundation

// MARK: - PercentSpacingPass

extension LayoutTree {
    private static let spacingProperties: [(property: StyleProperty, value: @Sendable (BoxStyle.Spacing) -> CGFloat)] = [
        (.marginTop, { $0.margin.top }), (.marginRight, { $0.margin.right }), (.marginBottom, { $0.margin.bottom }), (.marginLeft, { $0.margin.left }),
        (.paddingTop, { $0.padding.top }), (.paddingRight, { $0.padding.right }), (.paddingBottom, { $0.padding.bottom }), (.paddingLeft, { $0.padding.left }),
    ]

    // CSS 2.1 §10.1: an absolute box is measured against the padding box around it, and the root element against the page.
    mutating func resolveOwnSpacing(of id: LayoutID) {
        guard inputs.hasSpacingPercentages, !hasExtraNodes(id) else { return }
        if isOutOfFlow(id) {
            let box: Rect = containingBox(of: id)
            resolveSpacing(of: domID(of: id), against: box.right - box.left, zoom: resolvedZoom(id))
        } else if let parent: LayoutID = parentID(of: id), isDocument(parent) {
            resolveSpacing(of: domID(of: id), against: width(parent), zoom: resolvedZoom(id))
        }
    }

    // CSS 2.1 §8.3 and §8.4: the percentages of everything that has this block as its containing block.
    mutating func resolveSpacing(inside id: LayoutID) {
        guard inputs.hasSpacingPercentages, !holdsReplacedElement(id) else { return }
        if hasExtraNodes(id) {
            resolveSpacing(inFlow: self[block: id].content.extraNodes, of: id)
        } else if isTableRoot(id) {
            resolveTableSpacing(in: id)
        } else if isGridContainer(id) || isFlexContainer(id) {
            resolveItemSpacing(in: id)
        } else if !isTableBox(id) {
            resolveSpacing(inFlow: inputs.children(domID(of: id)), of: id)
        }
    }

    // CSS Grid 1 §6.2: the area of an item is its containing block.
    mutating func resolveSpacing(ofItem item: LayoutID, against areaWidth: CGFloat) {
        guard inputs.hasSpacingPercentages, !hasExtraNodes(item) else { return }
        resolveSpacing(of: domID(of: item), against: areaWidth, zoom: resolvedZoom(item))
    }

    // CSS 2.1 §8.4: Saka lays out the label of a button in lines of its own, so the button is the containing block of everything in it.
    mutating func resolveSpacing(inButton id: LayoutID) {
        let zoom: CGFloat = zoom(id)
        let length: CGFloat = zoom == 0 ? 0 : width(id) / zoom
        var pending: [NodeID] = inputs.children(domID(of: id))
        while let node: NodeID = pending.popLast() {
            guard inputs.tag(node) != nil else { continue }
            _ = setSpacingBase(length, of: node)
            pending.append(contentsOf: inputs.children(node))
        }
    }

    // MARK: - Contents

    private mutating func resolveSpacing(inFlow nodes: [NodeID], of id: LayoutID) {
        let containing: CGFloat = width(id)
        let zoom: CGFloat = zoom(id)
        var pending: [NodeID] = nodes
        while let node: NodeID = pending.popLast() {
            guard inputs.tag(node) != nil, !inputs.isAbsolute(node) else { continue }
            resolveSpacing(of: node, against: containing, zoom: zoom * boxZoom(node))
            if inputs.isInlineContainer(node) { pending.append(contentsOf: inputs.children(node)) }
        }
    }

    private mutating func resolveItemSpacing(in id: LayoutID) {
        let isGrid: Bool = isGridContainer(id)
        for node: NodeID in inputs.boxChildren(domID(of: id)) where inputs.style(node).layout.display.isBlockLevel && !inputs.isAbsolute(node) {
            if isGrid, Self.isItem(inputs.style(node).layout) { continue }
            resolveSpacing(of: node, against: width(id), zoom: zoom(id) * boxZoom(node))
        }
    }

    // CSS 2.1 §17.5.2 leaves open what a percentage of a cell is of. Saka takes the width of the table.
    private mutating func resolveTableSpacing(in id: LayoutID) {
        var pending: [NodeID] = inputs.boxChildren(domID(of: id))
        while let node: NodeID = pending.popLast() {
            guard inputs.style(node).layout.display.isBlockLevel, !inputs.isAbsolute(node) else { continue }
            if case .tablePart(let part) = inputs.style(node).layout.display, part == .row || part.isGroup {
                pending.append(contentsOf: inputs.boxChildren(node))
            } else {
                resolveSpacing(of: node, against: width(id), zoom: zoom(id) * boxZoom(node))
            }
        }
    }

    private func boxZoom(_ node: NodeID) -> CGFloat {
        let style: ComputedStyle = inputs.style(node)
        return style.layout.display.isBlockLevel || inputs.isInlineBox(node) ? style.box.zoom ?? 1 : 1
    }

    // MARK: - One box

    private mutating func resolveSpacing(of node: NodeID, against containing: CGFloat, zoom: CGFloat) {
        guard let change: (old: BoxStyle.Spacing, new: BoxStyle.Spacing) = setSpacingBase(zoom == 0 ? 0 : containing / zoom, of: node) else { return }
        if let id: LayoutID = primaryLayout(for: node), isBlock(id) { self[block: id].paint.style = nil }
        for (property, value): (StyleProperty, @Sendable (BoxStyle.Spacing) -> CGFloat) in Self.spacingProperties where value(change.old) != value(change.new) {
            markCurrentDependents(of: .style(node, property))
        }
    }

    private mutating func markCurrentDependents(of key: FieldKey) {
        for dependent in dependencies.fields(for: key) {
            guard case .layout(let id, let field) = dependent.target, LayoutInputTable.inputs(for: id, field: field, in: self).contains(key) else { continue }
            markField(field, at: id)
        }
    }
}
