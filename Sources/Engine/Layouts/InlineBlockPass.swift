import Foundation

// MARK: - InlineBlockPass

// CSS 2.1 §9.2.4: an inline-block is a block box inside, and one piece of a line outside. Saka lays it out while
// the lines around it are broken. Then its line gives it a place, and a box that moved is laid out there again.
extension LayoutTree {
    func isInlineBox(_ id: LayoutID) -> Bool {
        guard isBlock(id), !hasExtraNodes(id), let parent: LayoutID = parentID(of: id), !isDocument(parent) else { return false }
        return inputs.isInlineBox(domID(of: id))
    }

    // CSS 2.1 §10.1: the containing block of an inline-block is the block around its line, not the line.
    func blockAround(_ id: LayoutID) -> LayoutID? {
        guard let parent: LayoutID = parentID(of: id) else { return nil }
        return isLine(parent) && isBlock(id) ? parentID(of: parent) : parent
    }

    func inlineBoxes(in line: LayoutID) -> [LayoutID] {
        guard self[line: line].content.holdsBoxes else { return [] }
        return childrenIDs(of: line).filter({ isBlock($0) })
    }

    func hasChangedInlineBox(_ id: LayoutID) -> Bool {
        return childrenIDs(of: id).contains(where: { (line: LayoutID) -> Bool in
            isLine(line) && inlineBoxes(in: line).contains(where: { blockLayoutNeeded($0) })
        })
    }

    // MARK: - While lines are broken

    mutating func startInlineBox(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        in placement: inout InlinePlacement
    ) -> LayoutID {
        let box: LayoutID = inlineBox(id, element, index: index, in: &placement)
        measureInlineBox(box)
        placement.flushText(in: &self)
        makeRoom(for: LinePiece(index: index, width: outerInlineWidth(box), extent: .none), of: id, in: &placement)
        let origin: Point = Point(x: x(id) + placement.lineLeft + placement.cursorX, y: placement.lineTop)
        if self[document: rootID].floats.anchors[box]?.x != origin.x { moveInlineBox(box, to: origin) }
        return box
    }

    mutating private func inlineBox(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        in placement: inout InlinePlacement
    ) -> LayoutID {
        if let cached: LayoutID = resolve(placement.object(at: index)), contains(cached), isBlock(cached), !hasExtraNodes(cached),
            domID(of: cached) == element.id, blockAround(cached) == id
        {
            return cached
        }
        let box: LayoutID = makeBlock(dom: element.id, parent: id, previous: nil)
        placement.setObject(handle(box), at: index)
        return box
    }

    // CSS 2.1 §10.3.9: the width does not wait for the contents to be laid out, so the box starts on the right line.
    mutating private func measureInlineBox(_ box: LayoutID) {
        guard inlineWidth(of: box) == nil || isDirty(.width, at: box) || changedContents(of: box) else { return }
        let zoom: CGFloat = resolvedZoom(box)
        let available: CGFloat = width(blockAround(box)!)
        let width: CGFloat = usedBlockWidth(box, style: blockStyle(box), zoom: zoom)
        self[block: box].sizing.measured.widths = MeasuredWidths(
            kind: .used,
            zoom: zoom,
            available: available,
            widths: IntrinsicWidths(minContent: width, maxContent: width)
        )
    }

    private func inlineWidth(of box: LayoutID) -> CGFloat? {
        guard let measured: MeasuredWidths = self[block: box].sizing.measured.widths, measured.kind == .used else { return nil }
        return measured.widths.maxContent
    }

    mutating private func outerInlineWidth(_ box: LayoutID) -> CGFloat {
        return (inlineWidth(of: box) ?? 0) + blockOutsideWidth(box, style: blockStyle(box), zoom: resolvedZoom(box))
    }

    mutating func placeInlineBox(
        _ box: LayoutID,
        of id: LayoutID,
        at index: Int,
        into placement: inout InlinePlacement
    ) {
        let extent: InlineExtent = inlineBoxExtent(box)
        setField(.ascent, extent.ascent, for: box)
        setField(.descent, extent.descent, for: box)
        let width: CGFloat = outerInlineWidth(box)
        placement.flushText(in: &self)
        makeRoom(for: LinePiece(index: index, width: width, extent: extent), of: id, in: &placement)
        let advance: InlineAdvance = InlineAdvance(width: width, space: spaceAfterEmbed(id, at: index))
        placement.append(box, advance)
        placement.cursorX += advance.total
    }

    // CSS 2.1 §10.6.7: the box is tall enough for the floats in it.
    func inlineBoxHeight(_ box: LayoutID, content: CGFloat) -> CGFloat {
        let floats: [LayoutID: FloatBox] = self[document: rootID].floats.boxes
        return floats.reduce(content, { (height: CGFloat, float: (key: LayoutID, value: FloatBox)) -> CGFloat in
            guard contains(float.key), isStillIn(box, float.key), formattingRoot(of: float.key) == box else { return height }
            return max(height, float.value.rect.bottom - y(box))
        })
    }

    private func isStillIn(_ box: LayoutID, _ float: LayoutID) -> Bool {
        var current: LayoutID = float
        while current != box {
            guard let parent: LayoutID = parentID(of: current), childrenIDs(of: parent).contains(current) else { return false }
            current = parent
        }
        return true
    }

    // MARK: - Place

    func inlineBoxOrigin(_ box: LayoutID) -> Point {
        return self[document: rootID].floats.anchors[box] ?? Point(x: 0, y: 0)
    }

    mutating func moveInlineBox(_ box: LayoutID, to origin: Point) {
        let old: Point? = self[document: rootID].floats.anchors[box]
        guard old != origin else { return }
        self[document: rootID].floats.anchors[box] = origin
        if old?.x != origin.x { markField(.x, at: box) }
        if old?.y != origin.y { markField(.y, at: box) }
    }

    func inlineBoxFrame(
        _ id: LayoutID,
        style: BlockStyle,
        zoom: CGFloat
    ) -> (zoom: CGFloat, x: CGFloat, y: CGFloat, width: CGFloat) {
        let origin: Point = inlineBoxOrigin(id)
        let border: EdgeInsets = borderValues(id)
        return (
            zoom: zoom,
            x: origin.x + (style.box.margin.left + border.left + style.box.padding.left) * zoom,
            y: origin.y + (style.box.margin.top + border.top + style.box.padding.top) * zoom,
            width: inlineWidth(of: id) ?? 0
        )
    }

    // CSS 2.1 §10.8.1: the margin box stands with its baseline on the baseline of the line around it. A box without one
    // stands there with its bottom margin edge.
    private func inlineBoxExtent(_ box: LayoutID) -> InlineExtent {
        let total: CGFloat = height(box) + outsideHeight(box)
        guard let baseline: CGFloat = placesOwnChildren(box) ? firstBaseline(of: box) : lastBaseline(of: box) else { return InlineExtent(ascent: total, descent: 0) }
        let edges: EdgeInsets = domView(box).style.computed.box.outerEdges.scaled(by: zoom(box))
        let ascent: CGFloat = baseline - y(box) + edges.top
        return InlineExtent(ascent: ascent, descent: total - ascent)
    }
}
