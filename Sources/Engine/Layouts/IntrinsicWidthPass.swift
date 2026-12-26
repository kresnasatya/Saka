import Foundation

// MARK: - IntrinsicWidthPass

extension LayoutTree {
    func intrinsicWidths(of node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let element: LayoutElementView = node.element, let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom) {
            return widths
        }
        if inputs.isGridContainer(node.id) {
            return gridWidths(of: node, zoom: zoom, available: available)
        }
        var widths: IntrinsicWidths = .zero
        var line: IntrinsicLine = IntrinsicLine()
        for child: LayoutDOMView in inputs.boxChildren(node.id).map({ domView($0) }) {
            let layout: LayoutStyle = child.style.computed.layout
            if layout.position.kind == .absolute { continue }
            if layout.display.isBlockLevel {
                widths = widths.stacked(with: line.finish())
                widths = widths.stacked(with: blockWidths(child, zoom: zoom, available: available))
            } else {
                addInline(child, zoom: zoom, available: available, to: &line)
            }
        }
        return widths.stacked(with: line.finish())
    }

    // MARK: - Helpers

    func outsideWidth(_ node: LayoutDOMView, zoom: CGFloat) -> CGFloat {
        let box: BoxStyle = node.style.computed.box
        let ownZoom: CGFloat = zoom * (box.zoom ?? 1)
        let outside: CGFloat = box.spacing.margin.scaled(by: ownZoom).horizontal + box.paddingAndBorder.scaled(by: ownZoom).horizontal
        return node.element?.tag == "li" ? outside + liIndent : outside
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
        let width: CGFloat = embedLineWidth(element, available: available, zoom: zoom)
        guard width > 0 else { return nil }
        let size: BoxStyle.Size = element.style.computed.box.size
        let shrinks: Bool = size.width.map({ $0.percent != 0 }) == true || size.constraints.maxWidth.map({ $0.percent != 0 }) == true
        return IntrinsicWidths(minContent: shrinks ? embedLineWidth(element, available: 0, zoom: zoom) : width, maxContent: width)
    }

    func blockWidths(_ node: LayoutDOMView, zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        let style: ComputedStyle = node.style.computed
        let ownZoom: CGFloat = zoom * (style.box.zoom ?? 1)
        let edges: EdgeInsets = style.box.paddingAndBorder.scaled(by: ownZoom)
        let outside: CGFloat = outsideWidth(node, zoom: zoom)
        if let width: CGFloat = style.box.size.width?.fixed {
            let content: CGFloat = style.box.size.boxSizing.contentSize(
                specified: width * ownZoom,
                paddingAndBorder: edges.horizontal
            )
            return IntrinsicWidths(minContent: content, maxContent: content).widened(by: outside)
        }
        return intrinsicWidths(of: node, zoom: ownZoom, available: available).widened(by: outside)
    }

    private func addInline(
        _ node: LayoutDOMView,
        zoom: CGFloat,
        available: CGFloat,
        to line: inout IntrinsicLine
    ) {
        if let text: LayoutTextView = node.text {
            addText(text, zoom: zoom, to: &line)
            return
        }
        guard let element: LayoutElementView = node.element else { return }
        if element.tag == "br" {
            line.breakLine()
            return
        }
        if let widths: IntrinsicWidths = embedWidths(element, available: available, zoom: zoom) {
            line.addEmbed(widths, textFont: surroundingTextFont(of: element.id, zoom: zoom))
            return
        }
        let edges: EdgeInsets = element.style.computed.box.paddingAndBorder.scaled(by: zoom)
        line.addEdge(edges.left)
        for child in node.children {
            addInline(child, zoom: zoom, available: available, to: &line)
        }
        line.addEdge(edges.right)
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
            for word in words {
                line.addPiece(font.measure(String(word)) + font.spaceWidth, breaks: mode.wraps, textFont: font)
            }
        }
    }
}

// MARK: - IntrinsicLine

private struct IntrinsicLine {
    var current: CGFloat = 0
    var widths: IntrinsicWidths = .zero
    var followsEmbed: Bool = false

    mutating func addPiece(_ width: CGFloat, breaks: Bool, textFont: BrowserFont) {
        if followsEmbed {
            current += textFont.spaceWidth
            followsEmbed = false
        }
        current += width
        let unbreakable: CGFloat = breaks ? width : current
        widths.minContent = max(widths.minContent, unbreakable)
    }

    mutating func addEmbed(_ embed: IntrinsicWidths, textFont: BrowserFont) {
        let smallest: CGFloat = widths.minContent
        addPiece(embed.maxContent, breaks: true, textFont: textFont)
        widths.minContent = max(smallest, embed.minContent)
        followsEmbed = true
    }

    mutating func addEdge(_ width: CGFloat) {
        current += width
    }

    mutating func breakLine() {
        widths.maxContent = max(widths.maxContent, current)
        current = 0
        followsEmbed = false
    }

    mutating func finish() -> IntrinsicWidths {
        breakLine()
        let result: IntrinsicWidths = widths
        widths = .zero
        return result
    }
}
