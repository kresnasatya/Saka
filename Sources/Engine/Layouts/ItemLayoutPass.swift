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

    // MARK: - Cells

    func itemCell(_ id: LayoutID) -> ItemCell? {
        return self[block: id].sizing.cell
    }

    mutating func setItemCell(_ cell: ItemCell?, for id: LayoutID) {
        let old: ItemCell? = itemCell(id)
        guard old != cell else { return }
        self[block: id].sizing.cell = cell
        if old == nil, isUsed(.height, at: id) { reindexDependencies(id) }
        if old?.origin.x != cell?.origin.x { markField(.x, at: id) }
        if old?.origin.y != cell?.origin.y { markField(.y, at: id) }
        if old?.width != cell?.width { markField(.width, at: id) }
        if old?.areaWidth != cell?.areaWidth, !embedsInside(id).isEmpty {
            markField(.inlineContent, at: id)
            for embed: LayoutID in embedsInside(id) { markField(.width, at: embed) }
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
        if let known: MeasuredWidths = self[block: item].sizing.widths, known.zoom == zoom, known.available == available, !blockLayoutNeeded(item) {
            return known.widths
        }
        profiler.count("layout.grid.measured")
        let widths: IntrinsicWidths = hasExtraNodes(item)
            ? runWidths(blockExtraNodes(item), zoom: zoom, available: available)
            : blockWidths(domView(item), zoom: zoom, available: available)
        self[block: item].sizing.widths = MeasuredWidths(zoom: zoom, available: available, widths: widths)
        return widths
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
