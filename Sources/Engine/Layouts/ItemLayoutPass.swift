import Foundation

// MARK: - ItemLayoutPass

extension LayoutTree {
    func placesOwnChildren(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.placesOwnChildren(domID(of: id))
    }

    // CSS Grid 1 §6: a grid makes other boxes from text than a block does.
    func changesFormatting(_ id: LayoutID) -> Bool {
        guard isDirty(.inlineContent, at: id) else { return false }
        return placesOwnChildren(id) || childrenIDs(of: id).contains(where: { isBlock($0) && itemCell($0) != nil })
    }

    // CSS Grid 1 §6: text that is only white space is not an item.
    func isBlankRun(_ run: [LayoutDOMView]) -> Bool {
        return run.allSatisfy({ $0.text?.text.allSatisfy(\.isWhitespace) == true })
    }

    func isItem(_ id: LayoutID) -> Bool {
        return hasExtraNodes(id) || Self.isItem(domView(id).style.computed.layout)
    }

    static func isItem(_ layout: LayoutStyle) -> Bool {
        return layout.position.kind != .absolute && layout.position.kind != .fixed
    }

    func itemContents(of node: LayoutDOMView) -> [[LayoutDOMView]] {
        var contents: [[LayoutDOMView]] = []
        var run: [LayoutDOMView] = []
        func endRun() {
            if !run.isEmpty, !isBlankRun(run) { contents.append(run) }
            run = []
        }
        for child: LayoutDOMView in inputs.boxChildren(node.id).map({ domView($0) }) {
            let layout: LayoutStyle = child.style.computed.layout
            guard layout.display.isBlockLevel else {
                run.append(child)
                continue
            }
            endRun()
            if Self.isItem(layout) { contents.append([child]) }
        }
        endRun()
        return contents
    }

    // CSS Grid 1 §9.2 and CSS Flexbox 1 §4.1: a box out of the flow is not an item and starts at the
    // content edge of the container. Saka lays a fixed box out there.
    mutating func leavesFlow(_ box: LayoutID) -> Bool {
        setItemCell(nil, for: box)
        guard isOutOfFlow(box) else { return true }
        noteAbsoluteBox(box)
        markStaticPlace(of: box)
        return false
    }

    // CSS 2.1 §10.3.7 and §10.6.4: the place of an absolute box without edges depends on how the box around it is laid out.
    private mutating func markStaticPlace(of box: LayoutID) {
        let insets: Insets = inputs.style(domID(of: box)).layout.position.insets
        if insets.left == nil, insets.right == nil { markField(.x, at: box) }
        if insets.top == nil, insets.bottom == nil { markField(.y, at: box) }
    }

    mutating func markStaticPlaces(of id: LayoutID) {
        for child: LayoutID in childrenIDs(of: id) where isOutOfFlow(child) {
            reindexDependencies(child)
            markStaticPlace(of: child)
        }
    }

    // MARK: - Alignment

    func itemAlignment(_ id: LayoutID) -> ItemsStyle.Alignment {
        return hasExtraNodes(id) ? ItemsStyle.initial.alignment : domView(id).style.computed.layout.items.alignment
    }

    func usedAlignment(of item: LayoutID, in id: LayoutID) -> ItemAlignment {
        return itemAlignment(item).alignSelf ?? domView(id).style.computed.layout.items.alignment.alignItems
    }

    // CSS Grid 1 §10.2 and CSS Flexbox 1 §8.1: auto margins take the free space before the item is aligned.
    func autoMargins(of item: LayoutID) -> AutoMargins {
        return hasExtraNodes(item) ? [] : domView(item).style.computed.box.spacing.autoMargins
    }

    // CSS Flexbox 1 §9.4: only an automatic height is stretched. A percentage counts as one here.
    func hasAutomaticHeight(_ item: LayoutID) -> Bool {
        guard holdsReplacedElement(item) else { return specifiedHeight(item) == nil }
        return inputs.style(domID(of: item)).box.size.height?.fixed == nil
    }

    // MARK: - Cells

    func itemCell(_ id: LayoutID) -> ItemCell? {
        return self[block: id].sizing.cell
    }

    mutating func setItemCell(_ cell: ItemCell?, for id: LayoutID) {
        let old: ItemCell? = itemCell(id)
        if cell == nil { self[block: id].sizing.widths = nil }
        guard old != cell else { return }
        self[block: id].sizing.cell = cell
        if old == nil, isUsed(.height, at: id) { reindexDependencies(id) }
        if old?.origin.x != cell?.origin.x { markField(.x, at: id) }
        if old?.origin.y != cell?.origin.y { markField(.y, at: id) }
        if old?.width != cell?.width { markField(.width, at: id) }
        if old?.room != cell?.room || old?.stretchedHeight != cell?.stretchedHeight, !embedsInside(id).isEmpty {
            markField(.inlineContent, at: id)
            for embed: LayoutID in embedsInside(id) {
                markField(.width, at: embed)
                markField(.height, at: embed)
            }
        }
        if old?.stretchedHeight != cell?.stretchedHeight { markField(.height, at: id) }
    }

    mutating func releaseItemCells(of id: LayoutID) {
        for child: LayoutID in childrenIDs(of: id) where isBlock(child) && itemCell(child) != nil {
            setItemCell(nil, for: child)
            reindexDependencies(child)
        }
    }

    func itemFrame(
        _ id: LayoutID,
        style: BlockStyle,
        cell: ItemCell,
        zoom: CGFloat
    ) -> (zoom: CGFloat, x: CGFloat, y: CGFloat, width: CGFloat) {
        let parent: LayoutID = parentID(of: id)!
        let isAnonymous: Bool = hasExtraNodes(id)
        let border: EdgeInsets = borderValues(id)
        let left: CGFloat = isAnonymous ? 0 : (style.box.margin.left + border.left + style.box.padding.left) * zoom
        let top: CGFloat = isAnonymous ? 0 : (style.box.margin.top + border.top + style.box.padding.top) * zoom
        let indent: CGFloat = !isAnonymous && domView(id).element?.tag == "li" ? liIndent : 0
        return (
            zoom: zoom,
            x: x(parent) + cell.origin.x + left + indent,
            y: y(parent) + cell.origin.y + top,
            width: max(0, cell.width - blockOutsideWidth(id, style: style, zoom: zoom) - indent)
        )
    }

    // MARK: - Sizes

    mutating func itemWidths(_ item: LayoutID, in id: LayoutID) -> IntrinsicWidths {
        let zoom: CGFloat = zoom(id)
        let available: CGFloat = width(id)
        if let known: MeasuredWidths = knownWidths(of: item, .outer, zoom: zoom, available: available) { return known.widths }
        profiler.count("layout.grid.measured")
        let widths: IntrinsicWidths = hasExtraNodes(item)
            ? runWidths(blockExtraNodes(item), zoom: zoom, available: available)
            : blockWidths(domView(item), zoom: zoom, available: available)
        self[block: item].sizing.widths = MeasuredWidths(kind: .outer, zoom: zoom, available: available, widths: widths)
        return widths
    }

    func knownWidths(of item: LayoutID, _ kind: MeasuredWidths.Kind, zoom: CGFloat, available: CGFloat) -> MeasuredWidths? {
        guard let known: MeasuredWidths = self[block: item].sizing.widths, known.kind == kind, known.zoom == zoom, known.available == available else { return nil }
        return known
    }

    mutating func forgetChangedWidths(of items: [LayoutID]) {
        for item: LayoutID in items {
            guard let kind: MeasuredWidths.Kind = self[block: item].sizing.widths?.kind, changedWidths(of: item, kind) else { continue }
            self[block: item].sizing.widths = nil
        }
    }

    private func changedWidths(of item: LayoutID, _ kind: MeasuredWidths.Kind) -> Bool {
        switch kind {
        case .outer: return blockLayoutNeeded(item)
        case .content:
            return hasDirtyDescendants(at: item) || isDirty(.inlineContent, at: item) || isDirty(.children, at: item) || isDirty(.height, at: item)
                || !self[block: item].changes.childChanges.isEmpty
        }
    }

    func itemHeight(_ id: LayoutID) -> CGFloat {
        return heightLimits(id, zoom: zoom(id)).clamp(specifiedHeight(id) ?? blockContentHeight(id)) + outsideHeight(id)
    }

    func outsideHeight(_ id: LayoutID) -> CGFloat {
        guard !hasExtraNodes(id) else { return 0 }
        let margin: EdgeInsets = domView(id).style.computed.box.spacing.margin.scaled(by: zoom(id))
        return margin.vertical + paddingVertical(id) + borderWidths(id).vertical
    }

    func stretchedHeight(_ id: LayoutID) -> CGFloat? {
        if isOutOfFlow(id) { return heightBetweenEdges(id) }
        return itemCell(id)?.stretchedHeight.map({ max(0, $0 - outsideHeight(id)) })
    }
}
