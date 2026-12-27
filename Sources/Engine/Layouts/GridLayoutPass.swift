import Foundation

// MARK: - GridLayoutPass

extension LayoutTree {
    static let gridContainerProperties: [StyleProperty] = [.gridTemplateColumns, .rowGap, .columnGap, .alignItems, .justifyItems]
    static let gridItemProperties: [StyleProperty] = [.gridColumnStart, .gridColumnEnd, .gridRowStart, .gridRowEnd, .alignSelf, .justifySelf, .overflow]

    func isGridContainer(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.isGridContainer(domID(of: id))
    }

    func gridCell(_ id: LayoutID) -> GridCell? {
        return self[block: id].sizing.cell
    }

    func openGrid(_ id: LayoutID) -> OpenGrid {
        return OpenGrid(id: id, outOfFlow: childrenIDs(of: id).filter({ !isGridItem($0) }))
    }

    // CSS Grid 1 §11.1: the columns first, then the rows from the heights the items get in them.
    mutating func nextGridItem(_ grid: inout OpenGrid) -> LayoutID? {
        if case .outOfFlow(let boxes) = grid.step {
            if let box: LayoutID = nextOutOfFlowBox(&grid, boxes) { return box }
            startMeasuring(&grid)
        }
        if case .measuring(let pass, let order, let cursor) = grid.step {
            if let item: LayoutID = nextMeasuredItem(&grid, pass, order: order, cursor: cursor) { return item }
            startSettling(&grid, pass)
        }
        guard case .settling(let pass, let rows, _) = grid.step else { return nil }
        return nextSettledItem(&grid, pass, rows: rows)
    }

    private mutating func startMeasuring(_ grid: inout OpenGrid) {
        let pass: GridPass = placeColumns(of: grid.id)
        grid.start(.measuring(pass, order: rowOrder(pass.placement.areas), cursor: GridRowCursor()))
    }

    private func startSettling(_ grid: inout OpenGrid, _ pass: GridPass) {
        let rows: GridTracks = gridRows(pass)
        grid.start(.settling(pass, rows: pass.height.map({ rows.stretched(to: $0) }) ?? rows, contentHeight: rows.total))
    }

    private mutating func placeColumns(of id: LayoutID) -> GridPass {
        let items: [LayoutID] = childrenIDs(of: id).filter({ isGridItem($0) })
        let style: GridStyle = domView(id).style.computed.layout.grid
        let template: GridTemplate = GridTemplate(style, space: .definite(width(id)), zoom: zoom(id))
        let placement: GridPlacement = GridPlacement(items.map({ gridPlace(of: $0) }), explicitColumns: template.columns.count)
        let grid: GridColumns = template.columns(for: placement)
        let columns: GridTracks = columnTracks(items, grid, template, in: id)
        let height: CGFloat? = specifiedHeight(id) ?? stretchedHeight(id)
        let rowGap: CGFloat = max(0, style.gap.row?.resolved(available: height ?? 0, zoom: zoom(id)) ?? 0)
        placeColumnCells(items, grid.areas, columns: columns, in: id)
        return GridPass(items: items, placement: placement, height: height, rowGap: rowGap)
    }

    mutating func releaseGridCells(of id: LayoutID) {
        for child: LayoutID in childrenIDs(of: id) where isBlock(child) && gridCell(child) != nil {
            setGridCell(nil, for: child)
            reindexDependencies(child)
        }
    }

    // CSS Grid 1 §6: a grid makes other boxes from text than a block does.
    func changesFormatting(_ id: LayoutID) -> Bool {
        guard isDirty(.inlineContent, at: id) else { return false }
        return isGridContainer(id) || childrenIDs(of: id).contains(where: { isBlock($0) && gridCell($0) != nil })
    }

    // CSS Grid 1 §6: text that is only white space is not an item.
    func isBlankRun(_ run: [LayoutDOMView]) -> Bool {
        return run.allSatisfy({ $0.text?.text.allSatisfy(\.isWhitespace) == true })
    }

    // MARK: - Items

    // CSS Grid 1 §9.2: a box out of the flow is not an item and starts at the content edge of the grid.
    private mutating func nextOutOfFlowBox(_ grid: inout OpenGrid, _ boxes: [LayoutID]) -> LayoutID? {
        while let index: Int = grid.popIndex(below: boxes.count) {
            setGridCell(nil, for: boxes[index])
            guard isOutOfFlow(boxes[index]) else { return boxes[index] }
            noteAbsoluteBox(boxes[index])
        }
        return nil
    }

    private func isGridItem(_ id: LayoutID) -> Bool {
        return hasExtraNodes(id) || Self.isGridItem(domView(id).style.computed.layout)
    }

    private static func isGridItem(_ layout: LayoutStyle) -> Bool {
        return layout.position.kind != .absolute && layout.position.kind != .fixed
    }

    private func gridPlace(of id: LayoutID) -> GridStyle.Place {
        return hasExtraNodes(id) ? GridStyle.initial.place : domView(id).style.computed.layout.grid.place
    }

    private mutating func setGridCell(_ cell: GridCell?, for id: LayoutID) {
        let old: GridCell? = gridCell(id)
        guard old != cell else { return }
        self[block: id].sizing.cell = cell
        if old == nil, isUsed(.height, at: id) { reindexDependencies(id) }
        if old?.origin.x != cell?.origin.x { markField(.x, at: id) }
        if old?.origin.y != cell?.origin.y { markField(.y, at: id) }
        if old?.width != cell?.width { markField(.width, at: id) }
        if old?.stretchedHeight != cell?.stretchedHeight { markField(.height, at: id) }
    }

    func gridItemFrame(
        _ id: LayoutID,
        style: BlockStyle,
        cell: GridCell,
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

    // MARK: - Columns

    private mutating func columnTracks(
        _ items: [LayoutID],
        _ grid: GridColumns,
        _ template: GridTemplate,
        in id: LayoutID
    ) -> GridTracks {
        var measured: [GridTrackItem] = []
        for (item, area): (LayoutID, GridArea) in zip(items, grid.areas) where area.columns.contains(where: { grid.tracks[$0].needsContent }) {
            let widths: IntrinsicWidths = itemWidths(item, in: id)
            measured.append(hasExtraNodes(item)
                ? GridTrackItem(tracks: area.columns, widths: widths)
                : gridTrackItem(domView(item), area.columns, widths: widths, zoom: zoom(id)))
        }
        return GridTrackSizer.size(grid.tracks, items: measured, space: template.space, gap: template.gap)
    }

    private mutating func itemWidths(_ item: LayoutID, in id: LayoutID) -> IntrinsicWidths {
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

    // CSS Grid 1 §6.6
    private func gridTrackItem(_ node: LayoutDOMView, _ tracks: Range<Int>, widths: IntrinsicWidths, zoom: CGFloat) -> GridTrackItem {
        let style: ComputedStyle = node.style.computed
        let minimum: GridTrackItem.Minimum
        if style.box.size.width?.fixed != nil {
            minimum = .size
        } else {
            minimum = style.layout.overflow.scrolls ? .none : .content
        }
        return GridTrackItem(tracks: tracks, widths: widths, edges: outsideWidth(node, zoom: zoom), minimum: minimum)
    }

    private mutating func placeColumnCells(_ items: [LayoutID], _ areas: [GridArea], columns: GridTracks, in id: LayoutID) {
        let isRightToLeft: Bool = domView(id).style.computed.text.direction == .rtl
        for (item, area): (LayoutID, GridArea) in zip(items, areas) {
            let areaWidth: CGFloat = columns.length(of: area.columns)
            var cell: GridCell = gridCell(item) ?? GridCell(origin: Point(x: 0, y: 0), width: 0, stretchedHeight: nil)
            let alignment: ItemAlignment = itemAlignment(item).justifySelf ?? domView(id).style.computed.layout.grid.alignment.justifyItems
            cell.width = usedItemWidth(item, areaWidth: areaWidth, fills: alignment.fills, in: id)
            let start: CGFloat = columns.start(of: area.columns) + alignment.offset(in: areaWidth - cell.width, isRightToLeft: isRightToLeft)
            cell.origin.x = isRightToLeft ? width(id) - start - cell.width : start
            setGridCell(cell, for: item)
        }
    }

    private func itemAlignment(_ id: LayoutID) -> GridStyle.Alignment {
        return hasExtraNodes(id) ? GridStyle.initial.alignment : domView(id).style.computed.layout.grid.alignment
    }

    // CSS Grid 1 §6.2: an item without a width fills its columns, or fits its content when it is aligned.
    private mutating func usedItemWidth(_ item: LayoutID, areaWidth: CGFloat, fills: Bool, in id: LayoutID) -> CGFloat {
        let hasWidth: Bool = !hasExtraNodes(item) && domView(item).style.computed.box.size.width?.fixed != nil
        guard hasWidth || !fills else { return areaWidth }
        let widths: IntrinsicWidths = itemWidths(item, in: id)
        return min(max(widths.minContent, areaWidth), widths.maxContent)
    }

    private mutating func nextMeasuredItem(
        _ grid: inout OpenGrid,
        _ pass: GridPass,
        order: [Int],
        cursor start: GridRowCursor
    ) -> LayoutID? {
        var cursor: GridRowCursor = start
        if grid.next > 0 { growRow(&cursor, by: order[grid.next - 1], in: pass) }
        while let position: Int = grid.popIndex(below: order.count) {
            let index: Int = order[position]
            let item: LayoutID = pass.items[index]
            cursor.enter(pass.placement.areas[index].rows.lowerBound, gap: pass.rowGap)
            if moveRowCell(item, to: cursor.top) {
                grid.step = .measuring(pass, order: order, cursor: cursor)
                return item
            }
            growRow(&cursor, by: index, in: pass)
        }
        return nil
    }

    private func growRow(_ cursor: inout GridRowCursor, by index: Int, in pass: GridPass) {
        guard pass.placement.areas[index].rows.count == 1 else { return }
        cursor.grow(to: itemHeight(pass.items[index]))
    }

    private func rowOrder(_ areas: [GridArea]) -> [Int] {
        return areas.indices.sorted(by: { (areas[$0].rows.lowerBound, $0) < (areas[$1].rows.lowerBound, $1) })
    }

    private mutating func moveRowCell(_ item: LayoutID, to top: CGFloat) -> Bool {
        guard var cell: GridCell = gridCell(item), blockLayoutNeeded(item) else { return false }
        cell.origin.y = top
        setGridCell(cell, for: item)
        return true
    }

    // MARK: - Rows

    private func gridRows(_ pass: GridPass) -> GridTracks {
        let heights: [GridTrackItem] = zip(pass.items, pass.placement.areas).map({ (item: LayoutID, area: GridArea) -> GridTrackItem in
            let height: CGFloat = itemHeight(item)
            return GridTrackItem(tracks: area.rows, widths: IntrinsicWidths(minContent: height, maxContent: height), minimum: .size)
        })
        return GridTrackSizer.size(Array(repeating: .auto, count: pass.placement.rowCount), items: heights, space: .maxContent, gap: pass.rowGap)
    }

    private func itemHeight(_ id: LayoutID) -> CGFloat {
        return (specifiedHeight(id) ?? blockContentHeight(id)) + outsideHeight(id)
    }

    private func outsideHeight(_ id: LayoutID) -> CGFloat {
        guard !hasExtraNodes(id) else { return 0 }
        let margin: EdgeInsets = domView(id).style.computed.box.spacing.margin.scaled(by: zoom(id))
        return margin.vertical + paddingVertical(id) + borderWidths(id).vertical
    }

    func stretchedHeight(_ id: LayoutID) -> CGFloat? {
        if isOutOfFlow(id) { return heightBetweenEdges(id) }
        return gridCell(id)?.stretchedHeight.map({ max(0, $0 - outsideHeight(id)) })
    }

    // CSS Grid 1 §6.2: an item without a height fills its rows, unless it is aligned or replaced.
    private mutating func nextSettledItem(_ grid: inout OpenGrid, _ pass: GridPass, rows: GridTracks) -> LayoutID? {
        while let index: Int = grid.popIndex(below: pass.items.count) {
            let item: LayoutID = pass.items[index]
            if settleRowCell(item, pass.placement.areas[index], rows: rows, in: grid.id) { return item }
        }
        return nil
    }

    private mutating func settleRowCell(_ item: LayoutID, _ area: GridArea, rows: GridTracks, in id: LayoutID) -> Bool {
        guard var cell: GridCell = gridCell(item) else { return false }
        let alignItems: ItemAlignment = domView(id).style.computed.layout.grid.alignment.alignItems
        let alignment: ItemAlignment = itemAlignment(item).alignSelf ?? alignItems
        let areaHeight: CGFloat = rows.length(of: area.rows)
        let isReplaced: Bool = inputs.tag(domID(of: item)).map({ LayoutInputs.replacedTags.contains($0) }) ?? false
        cell.origin.y = rows.start(of: area.rows) + alignment.offset(in: areaHeight - itemHeight(item))
        cell.stretchedHeight = alignment.fills && !isReplaced && specifiedHeight(item) == nil ? areaHeight : nil
        setGridCell(cell, for: item)
        return true
    }

    // MARK: - Widths of a whole grid

    // CSS Grid 1 §5.2: the smallest and the largest width of a grid are the sums of its columns.
    func gridWidths(
        of node: LayoutDOMView,
        _ contents: [[LayoutDOMView]],
        measured: [IntrinsicWidths],
        zoom: CGFloat
    ) -> IntrinsicWidths {
        let style: GridStyle = node.style.computed.layout.grid
        let places: [GridStyle.Place] = contents.map({ Self.isBox($0) ? $0[0].style.computed.layout.grid.place : GridStyle.initial.place })
        func total(_ space: GridSpace) -> CGFloat {
            let template: GridTemplate = GridTemplate(style, space: space, zoom: zoom)
            let grid: GridColumns = template.columns(for: GridPlacement(places, explicitColumns: template.columns.count))
            let items: [GridTrackItem] = contents.indices.map({ (index: Int) -> GridTrackItem in
                let tracks: Range<Int> = grid.areas[index].columns
                guard Self.isBox(contents[index]) else { return GridTrackItem(tracks: tracks, widths: measured[index]) }
                return gridTrackItem(contents[index][0], tracks, widths: measured[index], zoom: zoom)
            })
            return GridTrackSizer.size(grid.tracks, items: items, space: space, gap: template.gap).total
        }
        return IntrinsicWidths(minContent: total(.minContent), maxContent: total(.maxContent))
    }

    func gridContents(of node: LayoutDOMView) -> [[LayoutDOMView]] {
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
            if Self.isGridItem(layout) { contents.append([child]) }
        }
        endRun()
        return contents
    }
}

// MARK: - Style

private extension TrackSize {
    var needsContent: Bool {
        guard case .length = minimum, case .length = maximum else { return true }
        return false
    }
}

private extension LayoutStyle.Overflow {
    var scrolls: Bool {
        return self == .hidden || self == .scroll || self == .auto
    }
}
