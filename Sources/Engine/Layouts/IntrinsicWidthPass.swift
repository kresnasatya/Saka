import Foundation

// MARK: - IntrinsicWidthPass

extension LayoutTree {
    func intrinsicWidths(of node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let element: LayoutElementView = node.element, let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom) {
            return widths
        }
        var open: [OpenWidthBox] = [openWidthBox(node, zoom: zoom)]
        while true {
            let last: Int = open.count - 1
            if let content: [LayoutDOMView] = open[last].nextContent {
                if let widths: IntrinsicWidths = contentWidths(content, in: open[last], available: available) {
                    open[last].measured.append(widths)
                } else {
                    open.append(openWidthBox(content[0], zoom: ownZoom(content[0], in: open[last].zoom)))
                }
                continue
            }
            let done: OpenWidthBox = open.removeLast()
            let widths: IntrinsicWidths = combinedWidths(done)
            guard let parent: Int = open.indices.last else { return widths }
            open[parent].measured.append(limited(widths, of: done.node, zoom: done.zoom).widened(by: outsideWidth(done.node, zoom: open[parent].zoom)))
        }
    }

    // MARK: - Contents of a box

    private func openWidthBox(_ node: LayoutDOMView, zoom: CGFloat) -> OpenWidthBox {
        let contents: [[LayoutDOMView]]
        if inputs.isTableBox(node.id) {
            contents = tableContents(tableStructure(of: node.id)).map({ $0.map({ domView($0) }) })
        } else {
            contents = inputs.placesOwnChildren(node.id) ? itemContents(of: node) : blockContents(of: node)
        }
        return OpenWidthBox(node: node, zoom: zoom, contents: contents)
    }

    private func blockContents(of node: LayoutDOMView) -> [[LayoutDOMView]] {
        var contents: [[LayoutDOMView]] = []
        var run: [LayoutDOMView] = []
        for child: LayoutDOMView in inputs.boxChildren(node.id).map({ domView($0) }) {
            let layout: LayoutStyle = child.style.computed.layout
            if layout.position.kind == .absolute { continue }
            guard layout.display.isBlockLevel else {
                run.append(child)
                continue
            }
            if !run.isEmpty { contents.append(run) }
            run = []
            contents.append([child])
        }
        if !run.isEmpty { contents.append(run) }
        return contents
    }

    private func contentWidths(_ content: [LayoutDOMView], in box: OpenWidthBox, available: CGFloat) -> IntrinsicWidths? {
        guard Self.isBox(content) else { return runWidths(content, zoom: box.zoom, available: available) }
        // CSS 2.1 §17.5.2.2: the written width of a cell counts for its column.
        if inputs.isTableBox(box.node.id), case .tablePart = content[0].style.computed.layout.display { return nil }
        return widthsWithoutContents(content[0], zoom: box.zoom, available: available)
    }

    private func combinedWidths(_ box: OpenWidthBox) -> IntrinsicWidths {
        if inputs.isTableBox(box.node.id) { return tableWidths(of: box) }
        if inputs.isGridContainer(box.node.id) {
            return gridWidths(of: box.node, box.contents, measured: box.measured, zoom: box.zoom)
        }
        if inputs.isFlexContainer(box.node.id), !inputs.isFlexColumn(box.node.id) {
            return flexWidths(of: box.node, box.contents, measured: box.measured, zoom: box.zoom)
        }
        return box.measured.reduce(.zero, { $0.stacked(with: $1) })
    }

    // CSS 2.1 §17.5.2.2: a written width gives way to the columns.
    private func tableWidths(of box: OpenWidthBox) -> IntrinsicWidths {
        let root: NodeID = box.node.id
        let total: IntrinsicWidths = tableSizer(tableStructure(of: root), box.measured, of: root, zoom: box.zoom).total
        let style: BoxStyle = box.node.style.computed.box
        guard let written: CGFloat = style.size.width?.fixed else { return total }
        let edges: CGFloat = style.paddingAndBorder.scaled(by: box.zoom).horizontal
        let content: CGFloat = max(total.minContent, style.size.boxSizing.contentSize(specified: written * box.zoom, paddingAndBorder: edges))
        return IntrinsicWidths(minContent: content, maxContent: content)
    }

    // MARK: - Helpers

    static func isBox(_ content: [LayoutDOMView]) -> Bool {
        return content.count == 1 && content[0].style.computed.layout.display.isBlockLevel
    }

    private func ownZoom(_ node: LayoutDOMView, in zoom: CGFloat) -> CGFloat {
        return zoom * (node.style.computed.box.zoom ?? 1)
    }

    func outsideWidth(_ node: LayoutDOMView, zoom: CGFloat) -> CGFloat {
        let box: BoxStyle = node.style.computed.box
        let ownZoom: CGFloat = zoom * (box.zoom ?? 1)
        return box.spacing.margin.scaled(by: ownZoom).horizontal + box.paddingAndBorder.scaled(by: ownZoom).horizontal
    }

    func runWidths(_ nodes: [LayoutDOMView], zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        var line: IntrinsicLine = IntrinsicLine()
        for node: LayoutDOMView in nodes {
            addInline(node, zoom: zoom, available: available, to: &line)
        }
        return line.finish()
    }

    // CSS Sizing 3 §5.2.1: a percentage makes the smallest width of a replaced element 0.
    private func embedWidths(_ element: LayoutElementView, available: CGFloat, zoom: CGFloat) -> IntrinsicWidths? {
        let width: CGFloat = embedLineWidth(element, available: ContainingSize(width: available, height: nil), zoom: zoom)
        guard width > 0 else { return nil }
        let size: BoxStyle.Size = element.style.computed.box.size
        let shrinks: Bool = size.width.map({ $0.percent != 0 }) == true || size.constraints.maximum.width.map({ $0.percent != 0 }) == true
        return IntrinsicWidths(minContent: shrinks ? embedLineWidth(element, available: ContainingSize(width: 0, height: nil), zoom: zoom) : width, maxContent: width)
    }

    func blockWidths(_ node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let widths: IntrinsicWidths = widthsWithoutContents(node, zoom: zoom, available: available) { return widths }
        let ownZoom: CGFloat = ownZoom(node, in: zoom)
        return limited(intrinsicWidths(of: node, zoom: ownZoom, available: available), of: node, zoom: ownZoom)
            .widened(by: outsideWidth(node, zoom: zoom))
    }

    // CSS Sizing 3 §5.2 and §5.2.1: the limits count too, but a percentage counts as 0 or as none.
    func limited(_ widths: IntrinsicWidths, of node: LayoutDOMView, zoom: CGFloat) -> IntrinsicWidths {
        let box: BoxStyle = node.style.computed.box
        let edges: CGFloat = box.paddingAndBorder.scaled(by: zoom).horizontal
        return box.size.widthLimits(in: SizeSpace(available: nil, zoom: zoom, edges: edges)).clamp(widths)
    }

    private func widthsWithoutContents(_ node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths? {
        if inputs.isTableBox(node.id) { return nil }
        let style: ComputedStyle = node.style.computed
        if let element: LayoutElementView = node.element, LayoutInputs.styleSizedTags.contains(element.tag) || style.box.size.width?.fixed == nil,
            let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom)
        {
            return widths.widened(by: style.box.spacing.margin.scaled(by: zoom).horizontal)
        }
        let ownZoom: CGFloat = ownZoom(node, in: zoom)
        let outside: CGFloat = outsideWidth(node, zoom: zoom)
        if let width: CGFloat = style.box.size.width?.fixed {
            let edges: EdgeInsets = style.box.paddingAndBorder.scaled(by: ownZoom)
            let content: CGFloat = style.box.size.boxSizing.contentSize(
                specified: width * ownZoom,
                paddingAndBorder: edges.horizontal
            )
            return limited(IntrinsicWidths(minContent: content, maxContent: content), of: node, zoom: ownZoom).widened(by: outside)
        }
        return nil
    }

    private func addInline(
        _ root: LayoutDOMView,
        zoom: CGFloat,
        available: CGFloat,
        to line: inout IntrinsicLine
    ) {
        var pending: [WidthStep] = [.enter(root)]
        while let step: WidthStep = pending.popLast() {
            switch step {
            case .leave(let edge):
                line.addEdge(edge)
            case .enter(let node):
                if let text: LayoutTextView = node.text {
                    addText(text, zoom: zoom, to: &line)
                    continue
                }
                guard let element: LayoutElementView = node.element, !inputs.isAbsolute(element.id) else { continue }
                if element.tag == "br" {
                    line.breakLine()
                    continue
                }
                if let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom) {
                    line.addEmbed(widths, textFont: surroundingTextFont(of: element.id, zoom: zoom))
                    continue
                }
                let edges: EdgeInsets = element.style.computed.box.paddingAndBorder.scaled(by: zoom)
                line.addEdge(edges.left)
                pending.append(.leave(edge: edges.right))
                for child in node.children.reversed() { pending.append(.enter(child)) }
            }
        }
    }

    private func addText(_ text: LayoutTextView, zoom: CGFloat, to line: inout IntrinsicLine) {
        let owner: NodeID = inputs.inheritedStyleOwner(text.ref.id)
        let mode: WhiteSpaceMode = inputs.style(owner).text.whiteSpace
        let font: BrowserFont = fontFor(text.ref.id, zoom: zoom)
        let segments: [String] = mode.keepsNewlines
            ? text.text.components(separatedBy: "\n")
            : [text.text]
        for (index, segment) in segments.enumerated() {
            if index > 0 {
                line.breakLine()
            }
            let words: [Substring] = mode.keepSpaces
                ? (segment.isEmpty ? [] : [Substring(segment)])
                : segment.split(whereSeparator: { $0.separatesWords })
            if mode.wraps, segment.first?.separatesWords == true { line.allowBreak() }
            for word in words {
                line.addWord(font.measure(String(word)), breaks: mode.wraps, textFont: font)
            }
            if mode.wraps, segment.last?.separatesWords == true { line.allowBreak() }
        }
    }
}

// MARK: - WidthStep

private enum WidthStep {
    case enter(LayoutDOMView)
    case leave(edge: CGFloat)
}

// MARK: - OpenWidthBox

private struct OpenWidthBox {
    let node: LayoutDOMView
    let zoom: CGFloat
    let contents: [[LayoutDOMView]]
    var measured: [IntrinsicWidths] = []

    var nextContent: [LayoutDOMView]? {
        return measured.count < contents.count ? contents[measured.count] : nil
    }
}

// MARK: - IntrinsicLine

private struct IntrinsicLine {
    var widths: IntrinsicWidths = .zero
    var followsEmbed: Bool = false
    var trailingSpace: CGFloat = 0
    private var cursor: (position: CGFloat, pieceStart: CGFloat) = (0, 0)

    private var current: CGFloat {
        get { return cursor.position }
        set { cursor.position = newValue }
    }

    // CSS Text 3 §4.1.2: the space after the last word of a line takes no room.
    mutating func addWord(_ width: CGFloat, breaks: Bool, textFont: BrowserFont) {
        addPiece(width, breaks: breaks, textFont: textFont)
        trailingSpace = textFont.spaceWidth
        current += trailingSpace
    }

    mutating func allowBreak() {
        cursor.pieceStart = current
    }

    mutating private func addPiece(_ width: CGFloat, breaks: Bool, textFont: BrowserFont) {
        if followsEmbed {
            current += textFont.spaceWidth
            followsEmbed = false
        }
        if breaks { cursor.pieceStart = current }
        current += width
        widths.minContent = max(widths.minContent, current - cursor.pieceStart)
    }

    mutating func addEmbed(_ embed: IntrinsicWidths, textFont: BrowserFont) {
        let smallest: CGFloat = widths.minContent
        addPiece(embed.maxContent, breaks: true, textFont: textFont)
        widths.minContent = max(smallest, embed.minContent)
        followsEmbed = true
        trailingSpace = 0
    }

    mutating func addEdge(_ width: CGFloat) {
        current += width
    }

    mutating func breakLine() {
        widths.maxContent = max(widths.maxContent, current - trailingSpace)
        cursor = (0, 0)
        trailingSpace = 0
        followsEmbed = false
    }

    mutating func finish() -> IntrinsicWidths {
        breakLine()
        let result: IntrinsicWidths = widths
        widths = .zero
        return result
    }
}
