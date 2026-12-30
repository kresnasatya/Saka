import Foundation

// MARK: - EmbedLayoutPass

extension LayoutTree {
    mutating func makeEmbed(
        dom: NodeID,
        data: EmbedData,
        parent: LayoutID,
        previous: LayoutID?
    ) -> LayoutID {
        let id: LayoutID = append(kind: .embed(data), dom: dom, parent: parent, previous: previous)
        setPrimary(id, for: dom)

        setChildrenClean([], of: id)
        setFontClean(inlineDefaultFont, for: id)
        setFieldClean(.ascent, inlineDefaultFont.ascent, for: id)
        setFieldClean(.descent, inlineDefaultFont.descent, for: id)
        for field in [
            LayoutField.zoom, .x, .y, .width, .height,
        ] {
            markUsed(field, at: id)
        }
        markAncestorsDirty(from: id)
        markField(.font, at: id)

        if case .button = data {
            setField(.x, 0, for: id)
            setField(.y, 0, for: id)
        }
        return id
    }

    func embedLayoutNeeded(_ id: LayoutID) -> Bool {
        if hasDirtyDescendants(at: id) {
            profiler.count("layout.dirtyDescendants")
            return true
        }
        let state: FieldState = self[node: id].state.fields.state
        return state.isDirty(.zoom) || state.isDirty(.width) || state.isDirty(.height)
            || state.isDirty(.font) || state.isDirty(.ascent) || state.isDirty(.descent)
    }

    mutating func layoutEmbedCommon(_ id: LayoutID) {
        if isDirty(.zoom, at: id) {
            setField(.zoom, resolvedZoom(id), for: id)
        }
        if isDirty(.font, at: id) {
            setFont(fontFor(domID(of: id), zoom: zoom(id)), for: id)
        }
    }

    /// CSS 2.1 §10.8.1: a replaced element sits on the baseline by the bottom
    /// of its margin box, so padding and border lift it and widen the line.
    mutating func embedSetAscentFromHeight(_ id: LayoutID) {
        setField(.ascent, height(id) + embedEdges(id).vertical, for: id)
        setField(.descent, 0, for: id)
    }

    mutating func layoutEmbed(_ id: LayoutID) {
        guard embedLayoutNeeded(id) else { return }
        switch self[embed: id] {
        case .image:
            layoutImage(id)
        case .input:
            layoutInput(id)
        case .button:
            layoutButton(id)
        case .iframe:
            layoutIframe(id)
        case .canvas:
            layoutCanvas(id)
        }
    }

    // MARK: - Image

    mutating func layoutImage(_ id: LayoutID) {
        let sizeDirty: Bool = isDirty(.width, at: id)
            || isDirty(.height, at: id)
            || isDirty(.zoom, at: id)
            || isDirty(.font, at: id)
        setDirtyDescendants(false, at: id)
        layoutEmbedCommon(id)
        guard sizeDirty else { return }
        guard let el = domView(id).element else { return }
        let size: Size = ReplacedSizing(
            metrics: EmbedMetrics(el),
            containing: embedContainingSize(id),
            zoom: zoom(id),
            edges: embedEdges(id)
        ).usedSize
        let usedHeight: CGFloat = size.height
        setField(.width, size.width, for: id)
        var data: ImageData
        if case .image(let current) = self[embed: id] {
            data = current
        } else {
            data = ImageData(imageHeight: 0)
        }
        data.imageHeight = usedHeight
        self[embed: id] = .image(data)
        setField(.height, usedHeight, for: id)
        embedSetAscentFromHeight(id)
    }

    // MARK: - Input

    mutating func layoutInput(_ id: LayoutID) {
        let sizeDirty: Bool = isDirty(.width, at: id)
            || isDirty(.height, at: id)
            || isDirty(.zoom, at: id)
            || isDirty(.font, at: id)
        setDirtyDescendants(false, at: id)
        layoutEmbedCommon(id)
        guard sizeDirty else { return }
        guard let element: LayoutElementView = domView(id).element else { return }
        let isInButton: Bool = parentID(of: id).flatMap({ parentID(of: $0) }).map({ isEmbed($0) }) ?? false
        let size: Size = inputUsedSize(element, containing: isInButton ? nil : embedContainingSize(id), zoom: zoom(id), edges: embedEdges(id))
        setField(.width, size.width, for: id)
        setField(.height, size.height, for: id)
        embedSetAscentFromHeight(id)
    }

    // MARK: - Button

    mutating func layoutButton(_ id: LayoutID) {
        guard embedLayoutNeeded(id) else { return }
        let descendantsDirty: Bool = hasDirtyDescendants(at: id)
        defer { setDirtyDescendants(false, at: id) }
        if isDirty(.x, at: id) {
            setField(.x, 0, for: id)
        }
        if isDirty(.y, at: id) {
            setField(.y, 0, for: id)
        }
        let contentDirty: Bool = descendantsDirty
            || isDirty(.width, at: id)
            || isDirty(.height, at: id)
            || isDirty(.zoom, at: id)
            || isDirty(.font, at: id)
        layoutEmbedCommon(id)
        guard contentDirty else { return }

        let pieces: [ButtonLabelPiece] = buttonLabelPieces(domView(id), zoom: zoom(id))
        guard let element: LayoutElementView = domView(id).element else { return }
        let sizing: ReplacedSizing = ReplacedSizing(metrics: EmbedMetrics(element), containing: embedContainingSize(id), zoom: zoom(id), edges: embedEdges(id))
        setField(.width, buttonWidth(sizing, pieces), for: id)

        setChildrenField([], of: id)
        newButtonLine(id)
        for piece in pieces {
            addButtonPiece(id, piece)
        }
        for child in childrenIDs(of: id) {
            layout(child)
        }

        let lines: CGFloat = childrenIDs(of: id).reduce(0) { $0 + height($1) }
        let contentHeight: CGFloat = lines == 0 ? font(id).linespace : lines
        let usedHeight: CGFloat = sizing.usedHeight(insteadOf: contentHeight)
        let above: CGFloat = max(0, usedHeight - contentHeight) / 2
        centerButtonLines(id, above: above)
        setField(.height, usedHeight, for: id)

        let edges: EdgeInsets = embedEdges(id)
        let ascent: CGFloat = font(id).ascent + edges.top + above
        setField(.ascent, ascent, for: id)
        setField(.descent, usedHeight == contentHeight ? font(id).descent + edges.bottom : usedHeight + edges.vertical - ascent, for: id)
    }

    // HTML §15.5.3: the contents of a button are centered between its top and bottom.
    mutating private func centerButtonLines(_ id: LayoutID, above: CGFloat) {
        guard above > 0, let first: LayoutID = childrenIDs(of: id).first else { return }
        self[line: first].placement.floatInsets.gap = above
        for line: LayoutID in childrenIDs(of: id) {
            markField(.y, at: line)
            layout(line)
        }
    }

    private func buttonWidth(_ sizing: ReplacedSizing, _ pieces: [ButtonLabelPiece]) -> CGFloat {
        return sizing.usedWidth(insteadOf: ButtonLabelPiece.shrinkToFit(pieces, available: sizing.containing.width - sizing.edges.horizontal))
    }

    mutating private func newButtonLine(_ id: LayoutID) {
        var data: ButtonData
        if case .button(let current) = self[embed: id] {
            data = current
        } else {
            data = ButtonData(cursorX: 0)
        }
        data.cursorX = 0
        self[embed: id] = .button(data)
        let previous: LayoutID? = childrenIDs(of: id).last
        let line: LayoutID = makeLine(dom: domID(of: id), parent: id, previous: previous)
        var children: [LayoutID] = childrenIDs(of: id)
        children.append(line)
        setChildrenField(children, of: id)
    }

    func buttonLabelPieces(_ node: LayoutDOMView, zoom: CGFloat) -> [ButtonLabelPiece] {
        var pieces: [ButtonLabelPiece] = []
        var pending: [LayoutDOMView] = node.children.reversed()
        while let next: LayoutDOMView = pending.popLast() {
            if let textNode = next.text {
                appendButtonWords(textNode.text, of: next.id, zoom: zoom, to: &pieces)
            } else if let el = next.element {
                if el.tag == "br" {
                    pieces.append(ButtonLabelPiece(kind: .lineBreak, dom: next.id, width: 0, spaceAfter: 0))
                } else if el.tag == "input" {
                    appendButtonInput(el, zoom: zoom, to: &pieces)
                } else {
                    pending.append(contentsOf: next.children.reversed())
                }
            }
        }
        return pieces
    }

    private func appendButtonWords(_ words: String, of id: NodeID, zoom: CGFloat, to pieces: inout [ButtonLabelPiece]) {
        let font: BrowserFont = fontFor(id, zoom: zoom)
        for word in words.split(whereSeparator: { $0.separatesWords }) {
            let text: String = String(word)
            let piece: ButtonLabelPiece = ButtonLabelPiece(
                kind: .word(text, font),
                dom: id,
                width: font.measure(text),
                spaceAfter: font.spaceWidth
            )
            ButtonLabelPiece.append(piece, textFont: font, to: &pieces)
        }
    }

    private func appendButtonInput(_ el: LayoutElementView, zoom: CGFloat, to pieces: inout [ButtonLabelPiece]) {
        let box: BoxStyle = el.style.computed.box
        let edges: EdgeInsets = box.paddingAndBorder.scaled(by: zoom)
        let content: CGFloat = inputUsedSize(el, containing: nil, zoom: zoom * (box.zoom ?? 1), edges: edges).width
        let piece: ButtonLabelPiece = ButtonLabelPiece(
            kind: .input,
            dom: el.id,
            width: content + edges.horizontal,
            spaceAfter: 0
        )
        ButtonLabelPiece.append(piece, textFont: surroundingTextFont(of: el.id, zoom: zoom), to: &pieces)
    }

    mutating private func addButtonPiece(_ id: LayoutID, _ piece: ButtonLabelPiece) {
        switch piece.kind {
        case .lineBreak:
            newButtonLine(id)
        case .word(let word, let font):
            placeButtonPiece(id, piece) { tree, line, previous in
                tree.makeText(
                    TextData(
                        payload: TextPayload(word: word, display: nil, fontOverride: font),
                        fragment: nil,
                        metrics: TextMetrics(width: 0, whiteSpace: .normal)
                    ),
                    dom: piece.dom,
                    parent: line,
                    previous: previous
                )
            }
        case .input:
            placeButtonPiece(id, piece) { tree, line, previous in
                tree.makeEmbed(dom: piece.dom, data: .input, parent: line, previous: previous)
            }
        }
    }

    mutating private func placeButtonPiece(
        _ id: LayoutID,
        _ piece: ButtonLabelPiece,
        make: (inout LayoutTree, LayoutID, LayoutID?) -> LayoutID
    ) {
        if buttonCursorX(id) + piece.width > width(id) { newButtonLine(id) }
        guard let line: LayoutID = childrenIDs(of: id).last else { return }
        let previous: LayoutID? = childrenIDs(of: line).last
        let child: LayoutID = make(&self, line, previous)
        var lineChildren: [LayoutID] = childrenIDs(of: line)
        lineChildren.append(child)
        setChildrenField(lineChildren, of: line)
        setButtonCursorX(id, piece.advance(from: buttonCursorX(id)))
    }

    private func buttonCursorX(_ id: LayoutID) -> CGFloat {
        guard case .button(let data) = self[embed: id] else { return 0 }
        return data.cursorX
    }

    mutating private func setButtonCursorX(_ id: LayoutID, _ value: CGFloat) {
        guard case .button(var data) = self[embed: id] else { return }
        data.cursorX = value
        self[embed: id] = .button(data)
    }

    // MARK: - Iframe

    mutating func layoutIframe(_ id: LayoutID) {
        let sizeDirty: Bool = isDirty(.width, at: id)
            || isDirty(.height, at: id)
            || isDirty(.zoom, at: id)
            || isDirty(.font, at: id)
        setDirtyDescendants(false, at: id)
        layoutEmbedCommon(id)
        guard sizeDirty else { return }
        guard let el = domView(id).element else { return }

        let metrics: EmbedMetrics = EmbedMetrics(el)
        let size: Size = iframeUsedSize(ReplacedSizing(
            metrics: metrics,
            containing: embedContainingSize(id),
            zoom: zoom(id),
            edges: embedEdges(id)
        ))
        setField(.width, size.width, for: id)
        setField(.height, size.height, for: id)
        embedSetAscentFromHeight(id)

        note(.iframeViewport(node: domID(of: id), width: width(id), height: height(id)))
    }

    // MARK: - Canvas

    mutating func layoutCanvas(_ id: LayoutID) {
        let sizeDirty: Bool = isDirty(.width, at: id)
            || isDirty(.height, at: id)
            || isDirty(.zoom, at: id)
            || isDirty(.font, at: id)
        setDirtyDescendants(false, at: id)
        layoutEmbedCommon(id)
        guard sizeDirty else { return }
        guard let el = domView(id).element else { return }
        let size: (width: CGFloat, height: CGFloat) = canvasContentSize(attributes: el.attributes)
        let metrics: EmbedMetrics = EmbedMetrics(el)
        let used: (width: CGFloat, height: CGFloat) = replacedUsedSize(
            metrics.canvasSize,
            metrics: metrics,
            zoom: zoom(id),
            edges: embedEdges(id)
        )
        setField(.width, used.width, for: id)
        setField(.height, used.height, for: id)
        embedSetAscentFromHeight(id)

        note(.canvasSize(
            node: domID(of: id),
            width: size.width,
            height: size.height,
            scale: pageZoom(id) * zoom(id)
        ))
    }
}

// MARK: - Embed metrics

struct EmbedMetrics {
    let image: (any BrowserImage)?
    let style: ComputedStyle
    let attributes: [String: String]
}

extension EmbedMetrics {
    init(_ el: LayoutElementView) {
        let style: ComputedStyle = el.style.computed
        self.init(image: style.layout.contentVisibility == .hidden ? nil : el.image, style: style, attributes: el.attributes)
    }
}

extension EmbedMetrics {
    // CSS Containment 2 §3.1: a replaced element that skips its contents has no natural size.
    var canvasSize: (width: CGFloat, height: CGFloat) {
        return style.layout.contentVisibility == .hidden ? (width: 0, height: 0) : canvasContentSize(attributes: attributes)
    }

    /// HTML's width and height attributes are presentational hints for the CSS
    /// properties, and CSS Sizing 3 §3.3 box-sizing applies to every element that accepts
    /// width or height, so it applies to them too.
    func specifiedContent(_ size: CGFloat, attribute: String, paddingAndBorder: CGFloat) -> CGFloat {
        guard attributes[attribute] != nil else { return size }
        return style.box.size.boxSizing.contentSize(specified: size, paddingAndBorder: paddingAndBorder)
    }

    var withoutPercentages: EmbedMetrics {
        var style: ComputedStyle = style
        if style.box.size.width?.fixed == nil { style.box.size.width = nil }
        var limits: BoxStyle.Size.Limits = style.box.size.constraints.limits
        if limits.minimum.width?.fixed == nil { limits.minimum.width = nil }
        if limits.maximum.width?.fixed == nil { limits.maximum.width = nil }
        style.box.size.constraints.limits = limits
        return EmbedMetrics(image: image, style: style, attributes: attributes)
    }
}

extension LayoutTree {
    private func embedEdgeZoom(_ id: LayoutID) -> CGFloat {
        return parentID(of: id).map({ zoom($0) }) ?? 1
    }

    func embedEdges(_ id: LayoutID) -> EdgeInsets {
        return inputs.style(domID(of: id)).box.paddingAndBorder.scaled(by: embedEdgeZoom(id))
    }

    func embedBorderWidths(_ id: LayoutID) -> EdgeInsets {
        return inputs.style(domID(of: id)).box.decoration.border.usedWidths.scaled(by: embedEdgeZoom(id))
    }

    func surroundingTextFont(of embed: NodeID, zoom: CGFloat) -> BrowserFont {
        return fontFor(inputs.parent(embed) ?? embed, zoom: zoom)
    }

    /// CSS 2.1 §10.1: percentages resolve against the containing block, the content edge of
    /// the block that owns the line, not the line, which floats may shorten.
    private func embedContainingSize(_ id: LayoutID) -> ContainingSize {
        guard let line: LayoutID = parentID(of: id) else { return ContainingSize(width: 0, height: nil) }
        return containingSize(inside: parentID(of: line) ?? line)
    }

    func containingSize(inside block: LayoutID) -> ContainingSize {
        // CSS Grid 1 §6.2: an item is sized within the containing block that its area makes.
        if holdsReplacedElement(block), let cell: ItemCell = itemCell(block) {
            switch cell.room {
            case .area(let width): return ContainingSize(width: width, height: nil)
            case .flexed(let width):
                let margin: EdgeInsets = inputs.style(domID(of: block)).box.spacing.margin.scaled(by: zoom(block))
                return ContainingSize(
                    width: width,
                    height: nil,
                    rule: .fixed(cell.width - margin.horizontal),
                    itemHeight: cell.height.inset(by: margin.vertical)
                )
            }
        }
        guard holdsReplacedElement(block), isOutOfFlow(block) else {
            return ContainingSize(width: width(embedContainer(in: block)), height: nil)
        }
        let box: Rect = containingBox(of: block)
        return ContainingSize(width: box.right - box.left, height: box.bottom - box.top)
    }

    func embedContainer(in block: LayoutID) -> LayoutID {
        guard holdsReplacedElement(block), itemCell(block) == nil, let parent: LayoutID = parentID(of: block) else { return block }
        return parent
    }

    // CSS Sizing 3 §5.2.1: a percentage counts as auto while the width it refers to is found from
    // the content. Saka does this for every input in a button.
    private func inputUsedSize(_ element: LayoutElementView, containing: ContainingSize?, zoom: CGFloat, edges: EdgeInsets) -> Size {
        let line: CGFloat = fontFor(element.ref.id, zoom: zoom).linespace
        let isToggle: Bool = ToggleKind(inputType: element.attributes["type"]) != nil
        let metrics: EmbedMetrics = EmbedMetrics(element)
        let sizing: ReplacedSizing = ReplacedSizing(
            metrics: containing == nil ? metrics.withoutPercentages : metrics,
            containing: containing ?? ContainingSize(width: 0, height: nil),
            zoom: zoom,
            edges: edges
        )
        return sizing.usedSize(insteadOf: (width: isToggle ? line : inputWidthPx * zoom, height: line))
    }

    func embedLineWidth(_ node: LayoutElementView, available: ContainingSize, zoom: CGFloat) -> CGFloat {
        let metrics: EmbedMetrics = EmbedMetrics(node)
        let edges: EdgeInsets = metrics.style.box.paddingAndBorder.scaled(by: zoom)
        let ownZoom: CGFloat = zoom * (metrics.style.box.zoom ?? 1)
        let content: CGFloat
        switch node.tag {
        case "img":
            let sizing: ReplacedSizing = ReplacedSizing(metrics: metrics, containing: available, zoom: ownZoom, edges: edges)
            return sizing.usedSize.width + edges.horizontal
        case "input":
            return inputUsedSize(node, containing: available, zoom: ownZoom, edges: edges).width + edges.horizontal
        case "button":
            let sizing: ReplacedSizing = ReplacedSizing(metrics: metrics, containing: available, zoom: ownZoom, edges: edges)
            return buttonWidth(sizing, buttonLabelPieces(node.ref, zoom: ownZoom)) + edges.horizontal
        case "iframe":
            let sizing: ReplacedSizing = ReplacedSizing(metrics: metrics, containing: available, zoom: ownZoom, edges: edges)
            return iframeUsedSize(sizing).width + edges.horizontal
        case "canvas":
            content = metrics.canvasSize.width * ownZoom
        default:
            return 0
        }
        let used: CGFloat = metrics.specifiedContent(content, attribute: "width", paddingAndBorder: edges.horizontal)
        return used + edges.horizontal
    }

    func embedExtent(_ node: LayoutElementView, in block: LayoutID) -> InlineExtent {
        let lineZoom: CGFloat = zoom(block)
        let style: ComputedStyle = node.style.computed
        let embedZoom: CGFloat = lineZoom * (style.box.zoom ?? 1)
        let edges: EdgeInsets = style.box.paddingAndBorder.scaled(by: lineZoom)
        let font: BrowserFont = fontFor(node.ref.id, zoom: embedZoom)
        let metrics: EmbedMetrics = EmbedMetrics(node)
        let containing: ContainingSize = containingSize(inside: block)
        switch node.tag {
        case "img":
            let size: Size = ReplacedSizing(
                metrics: metrics,
                containing: containing,
                zoom: embedZoom,
                edges: edges
            ).usedSize
            return InlineExtent(ascent: size.height + edges.vertical, descent: 0)
        case "input":
            let size: Size = inputUsedSize(node, containing: containing, zoom: embedZoom, edges: edges)
            return InlineExtent(ascent: size.height + edges.vertical, descent: 0)
        case "button":
            return InlineExtent(ascent: font.ascent + edges.top, descent: font.descent + edges.bottom)
        case "iframe":
            let size: Size = iframeUsedSize(ReplacedSizing(
                metrics: metrics,
                containing: containing,
                zoom: embedZoom,
                edges: edges
            ))
            return InlineExtent(ascent: size.height + edges.vertical, descent: 0)
        case "canvas":
            let size: (width: CGFloat, height: CGFloat) = replacedUsedSize(
                metrics.canvasSize,
                metrics: metrics,
                zoom: embedZoom,
                edges: edges
            )
            return InlineExtent(ascent: size.height + edges.vertical, descent: 0)
        default:
            return .zero
        }
    }
}

// MARK: - Shared embed measurements

let inputWidthPx: CGFloat = 200

func replacedUsedSize(
    _ size: (width: CGFloat, height: CGFloat),
    metrics: EmbedMetrics,
    zoom: CGFloat,
    edges: EdgeInsets
) -> (width: CGFloat, height: CGFloat) {
    return (
        metrics.specifiedContent(size.width * zoom, attribute: "width", paddingAndBorder: edges.horizontal),
        metrics.specifiedContent(size.height * zoom, attribute: "height", paddingAndBorder: edges.vertical)
    )
}

let iframeDefaultWidthPx: CGFloat = 300
let iframeDefaultHeightPx: CGFloat = 150

func iframeUsedSize(_ sizing: ReplacedSizing) -> Size {
    let own: (width: CGFloat, height: CGFloat) = replacedUsedSize(
        iframeDisplaySize(sizing.metrics),
        metrics: sizing.metrics,
        zoom: sizing.zoom,
        edges: sizing.edges
    )
    return sizing.usedSize(insteadOf: own)
}

func iframeDisplaySize(_ metrics: EmbedMetrics) -> (width: CGFloat, height: CGFloat) {
    let ratio: AspectRatio? = metrics.style.box.size.constraints.aspectRatio
    let widthAttr: Double? = metrics.attributes["width"].flatMap({ Double($0) })
    let heightAttr: Double? = metrics.attributes["height"].flatMap({ Double($0) })
    if metrics.style.layout.contentVisibility == .hidden { return (CGFloat(widthAttr ?? 0), CGFloat(heightAttr ?? 0)) }
    let content: (width: Double, height: Double)
    if let w = widthAttr, let h = heightAttr {
        content = (w, h)
    } else if let w = widthAttr {
        content = (w, ratio?.height(forWidth: w) ?? Double(iframeDefaultHeightPx))
    } else if let h = heightAttr {
        content = (ratio?.width(forHeight: h) ?? Double(iframeDefaultWidthPx), h)
    } else if let ratio {
        content = (Double(iframeDefaultWidthPx), ratio.height(forWidth: Double(iframeDefaultWidthPx)))
    } else {
        content = (Double(iframeDefaultWidthPx), Double(iframeDefaultHeightPx))
    }
    return (CGFloat(content.width), CGFloat(content.height))
}

let canvasDefaultWidthPx: CGFloat = 300
let canvasDefaultHeightPx: CGFloat = 150

// HTML §4.12.5 and §2.3.4.2 "rules for parsing non-negative integers"
func canvasContentSize(attributes: [String: String]) -> (width: CGFloat, height: CGFloat) {
    func length(_ name: String) -> CGFloat? {
        let digits: Substring? = attributes[name].map({ $0.drop(while: { " \t\n\r\u{0C}".contains($0) }) }).map({ ($0.first == "+" ? $0.dropFirst() : $0).prefix(while: { $0.isASCII && $0.isNumber }) })
        return digits.flatMap({ Int32($0) }).map({ CGFloat($0) })
    }
    return (length("width") ?? canvasDefaultWidthPx, length("height") ?? canvasDefaultHeightPx)
}

extension LayoutTree {
    mutating func attachEmbed(_ id: LayoutID, to line: LayoutID, previous: LayoutID?) {
        setPrevious(previous, of: id)
    }
}
