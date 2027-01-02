import Foundation

// MARK: - IntrinsicWidthPass

extension LayoutTree {
    func intrinsicWidths(of node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let tree: LayoutTree = measuringContent { return tree.intrinsicWidths(of: tree.domView(node.id), zoom: zoom, available: available) }
        if let element: LayoutElementView = node.element, let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom) {
            return widths
        }
        return combinedWidths(measured(openWidthBox(node, zoom: zoom), available: available))
    }

    func runWidths(_ nodes: [LayoutDOMView], zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let tree: LayoutTree = measuringContent { return tree.runWidths(nodes.map({ tree.domView($0.id) }), zoom: zoom, available: available) }
        return measured(OpenWidthBox(node: nodes[0], zoom: zoom, contents: [nodes]), available: available).measured[0]
    }

    private func measured(_ root: OpenWidthBox, available: CGFloat) -> OpenWidthBox {
        var open: [OpenWidthBox] = [root]
        var inlineBoxes: [NodeID: IntrinsicWidths] = [:]
        while true {
            let last: Int = open.count - 1
            if let content: [LayoutDOMView] = open[last].nextContent {
                if !Self.isBox(content) {
                    let space: RunSpace = RunSpace(zoom: open[last].zoom, available: available, boxes: inlineBoxes)
                    let boxes: [LayoutDOMView] = unmeasuredBoxes(in: content, space)
                    for box: LayoutDOMView in boxes {
                        inlineBoxes[box.id] = widthsWithoutContents(box, zoom: space.zoom, available: available)
                        if inlineBoxes[box.id] == nil { open.append(openWidthBox(box, zoom: ownZoom(box, in: space.zoom))) }
                    }
                    if boxes.isEmpty { open[last].measured.append(lineWidths(content, space)) }
                } else if let widths: IntrinsicWidths = contentWidths(content, in: open[last], available: available) {
                    open[last].measured.append(widths)
                } else {
                    open.append(openWidthBox(content[0], zoom: ownZoom(content[0], in: open[last].zoom)))
                }
                continue
            }
            guard last > 0 else { return open[last] }
            let done: OpenWidthBox = open.removeLast()
            let id: NodeID = done.node.id
            let outside: CGFloat = (inputs.contentSpacing(id).margin + inputs.contentEdges(id)).scaled(by: done.zoom).horizontal
            let widths: IntrinsicWidths = limited(combinedWidths(done), of: done.node, zoom: done.zoom).widened(by: outside)
            if inputs.isInlineBox(id) {
                inlineBoxes[id] = widths
            } else {
                open[last - 1].measured.append(widths)
            }
        }
    }

    private func unmeasuredBoxes(in run: [LayoutDOMView], _ space: RunSpace) -> [LayoutDOMView] {
        var found: [LayoutDOMView] = []
        var pending: [LayoutDOMView] = run
        while let node: LayoutDOMView = pending.popLast() {
            guard let element: LayoutElementView = node.element, !inputs.isAbsolute(element.id), !LayoutInputs.replacedTags.contains(element.tag) else { continue }
            if inputs.isInlineBox(element.id) {
                if space.boxes[element.id] == nil { found.append(node) }
            } else {
                pending.append(contentsOf: node.children)
            }
        }
        return found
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
        let edges: CGFloat = inputs.contentEdges(root).scaled(by: box.zoom).horizontal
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
        if let tree: LayoutTree = measuringContent { return tree.outsideWidth(tree.domView(node.id), zoom: zoom) }
        let ownZoom: CGFloat = ownZoom(node, in: zoom)
        return inputs.contentSpacing(node.id).margin.scaled(by: ownZoom).horizontal + inputs.contentEdges(node.id).scaled(by: ownZoom).horizontal
    }

    private func lineWidths(_ nodes: [LayoutDOMView], _ space: RunSpace) -> IntrinsicWidths {
        var line: IntrinsicLine = IntrinsicLine()
        for node: LayoutDOMView in nodes { addInline(node, in: space, to: &line) }
        return line.finish()
    }

    // CSS Sizing 3 §5.2.1: a percentage makes the smallest width of a replaced element 0.
    private func embedWidths(_ element: LayoutElementView, available: CGFloat, zoom: CGFloat) -> IntrinsicWidths? {
        let width: CGFloat = embedLineWidth(element, available: ContainingSize(width: available, height: nil), zoom: zoom, .content)
        guard width > 0 else { return nil }
        let size: BoxStyle.Size = element.style.computed.box.size
        let shrinks: Bool = size.width.map({ $0.percent != 0 }) == true || size.constraints.maximum.width.map({ $0.percent != 0 }) == true
        return IntrinsicWidths(minContent: shrinks ? embedLineWidth(element, available: ContainingSize(width: 0, height: nil), zoom: zoom, .content) : width, maxContent: width)
    }

    func blockWidths(_ node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let tree: LayoutTree = measuringContent { return tree.blockWidths(tree.domView(node.id), zoom: zoom, available: available) }
        if let widths: IntrinsicWidths = widthsWithoutContents(node, zoom: zoom, available: available) { return widths }
        let ownZoom: CGFloat = ownZoom(node, in: zoom)
        return limited(intrinsicWidths(of: node, zoom: ownZoom, available: available), of: node, zoom: ownZoom)
            .widened(by: outsideWidth(node, zoom: zoom))
    }

    // CSS Sizing 3 §5.2 and §5.2.1: the limits count too, but a percentage counts as 0 or as none.
    func limited(_ widths: IntrinsicWidths, of node: LayoutDOMView, zoom: CGFloat) -> IntrinsicWidths {
        let edges: CGFloat = inputs.contentEdges(node.id).scaled(by: zoom).horizontal
        return node.style.computed.box.size.widthLimits(in: SizeSpace(available: nil, zoom: zoom, edges: edges)).clamp(widths)
    }

    private func widthsWithoutContents(_ node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths? {
        if inputs.isTableBox(node.id) { return nil }
        let style: ComputedStyle = node.style.computed
        if let element: LayoutElementView = node.element, LayoutInputs.replacedTags.contains(element.tag) || style.box.size.width?.fixed == nil,
            let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom)
        {
            return widths.widened(by: inputs.contentSpacing(node.id).margin.scaled(by: zoom).horizontal)
        }
        let ownZoom: CGFloat = ownZoom(node, in: zoom)
        let outside: CGFloat = outsideWidth(node, zoom: zoom)
        if let width: CGFloat = style.box.size.width?.fixed {
            let edges: EdgeInsets = inputs.contentEdges(node.id).scaled(by: ownZoom)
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
        in space: RunSpace,
        to line: inout IntrinsicLine
    ) {
        let zoom: CGFloat = space.zoom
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
                if let widths: IntrinsicWidths = embedWidths(element, available: space.available, zoom: zoom) {
                    line.addEmbed(widths, breaks: wraps(around: element.id))
                    continue
                }
                if inputs.isInlineBox(element.id) {
                    line.addEmbed(space.boxes[element.id] ?? .zero, breaks: wraps(around: element.id))
                    continue
                }
                if element.tag == "wbr" { line.allowBreak() }
                let edges: EdgeInsets = (inputs.contentSpacing(element.id).margin + inputs.contentEdges(element.id)).scaled(by: zoom)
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
                ? mode.pieces(of: segment)
                : segment.split(whereSeparator: { $0.separatesWords })
            if mode.keepSpaces {
                for piece: Substring in words {
                    let width: CGFloat = font.measure(String(piece))
                    guard mode.endsInBreak(piece), let last: String.Index = piece.lastIndex(where: { !$0.separatesWords }) else {
                        line.addWord(width)
                        continue
                    }
                    let word: CGFloat = font.measure(String(piece[...last]))
                    line.addWord(word)
                    line.addSpace(width - word, breaks: true)
                }
                continue
            }
            if segment.first?.separatesWords == true { line.addSpace(font.spaceWidth, breaks: mode.wraps) }
            for (position, word): (Int, Substring) in words.enumerated() {
                if position > 0 { line.addSpace(font.spaceWidth, breaks: mode.wraps) }
                line.addWord(font.measure(String(word)))
            }
            if segment.last?.separatesWords == true { line.addSpace(font.spaceWidth, breaks: mode.wraps) }
        }
    }
}

// MARK: - WidthStep

private enum WidthStep {
    case enter(LayoutDOMView)
    case leave(edge: CGFloat)
}

// MARK: - RunSpace

private struct RunSpace {
    let zoom: CGFloat
    let available: CGFloat
    let boxes: [NodeID: IntrinsicWidths]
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
    private var widths: IntrinsicWidths = .zero
    private var trailingSpace: CGFloat = 0
    private var takesSpace: Bool = false
    private var cursor: (position: CGFloat, pieceStart: CGFloat) = (0, 0)

    mutating func addWord(_ width: CGFloat) {
        addPiece(width)
        trailingSpace = 0
        takesSpace = true
    }

    // CSS Text 3 §4.1.1 and §4.1.2: a space after another space, or at the start of a line, is dropped.
    mutating func addSpace(_ width: CGFloat, breaks: Bool) {
        guard takesSpace else {
            if breaks { allowBreak() }
            return
        }
        takesSpace = false
        trailingSpace = width
        cursor.position += width
        if breaks { allowBreak() }
    }

    mutating func allowBreak() {
        cursor.pieceStart = cursor.position
    }

    mutating private func addPiece(_ width: CGFloat) {
        cursor.position += width
        widths.minContent = max(widths.minContent, cursor.position - cursor.pieceStart)
    }

    mutating func addEmbed(_ embed: IntrinsicWidths, breaks: Bool) {
        if breaks { allowBreak() }
        widths.minContent = max(widths.minContent, cursor.position - cursor.pieceStart + embed.minContent)
        cursor.position += embed.maxContent
        if breaks { allowBreak() }
        trailingSpace = 0
        takesSpace = true
    }

    mutating func addEdge(_ width: CGFloat) {
        if width != 0 { addPiece(width) }
    }

    // CSS Text 3 §4.1.2: the space after the last word of a line takes no room.
    mutating func breakLine() {
        widths.maxContent = max(widths.maxContent, cursor.position - trailingSpace)
        cursor = (0, 0)
        trailingSpace = 0
        takesSpace = false
    }

    mutating func finish() -> IntrinsicWidths {
        breakLine()
        let result: IntrinsicWidths = widths
        widths = .zero
        return result
    }
}
