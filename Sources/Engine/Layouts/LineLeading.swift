import Foundation

// MARK: - LineLeading

// CSS 2.1 §10.8.1: half of the room that "line-height" adds to a font goes above the text, and half below it.
extension LayoutTree {
    func lineExtent(of node: NodeID, font: BrowserFont, zoom: CGFloat) -> InlineExtent {
        let style: TextStyle = inputs.style(node).text
        let height: CGFloat
        switch style.lineHeight {
        case .normal: return InlineExtent(font)
        case .number(let factor): height = factor * style.font.size * zoom
        case .length(let length): height = length * zoom
        }
        let half: CGFloat = (height - font.ascent - font.descent) / 2
        return InlineExtent(ascent: font.ascent + half, descent: font.descent + half)
    }

    func lineExtent(of node: NodeID, zoom: CGFloat) -> InlineExtent {
        return lineExtent(of: node, font: fontFor(node, zoom: zoom), zoom: zoom)
    }

    func lineFont(of text: NodeID, in block: LayoutID) -> LineFont {
        let zoom: CGFloat = zoom(block)
        let owner: NodeID = inputs.inheritedStyleOwner(text)
        let font: BrowserFont = fontFor(owner, zoom: zoom)
        let own: InlineExtent = lineExtent(of: owner, font: font, zoom: zoom)
        guard owner != lineStyleOwner(of: block) else { return LineFont(font: font, extent: own) }
        return LineFont(font: font, extent: own.union(inlineExtent(around: owner, in: block)))
    }

    // CSS 2.1 §10.8: the line is as tall as all the inline boxes in it, also those that only hold other ones.
    func inlineExtent(around node: NodeID, in block: LayoutID) -> InlineExtent {
        guard !holdsReplacedElement(block) else { return .none }
        let container: NodeID = lineStyleOwner(of: block)
        var extent: InlineExtent = .none
        var current: NodeID? = inputs.parent(node)
        while let parent: NodeID = current, parent != container, inputs.style(parent).layout.display == .inline {
            if countsWithoutText(parent) { extent = extent.union(lineExtent(of: parent, zoom: zoom(block))) }
            current = inputs.parent(parent)
        }
        return extent
    }

    // Quirks Mode §3.3: in an old page, an inline box without text of its own, padding or border does not count.
    private func countsWithoutText(_ node: NodeID) -> Bool {
        return inputs.mode == .standards || hasEdgeBeside(node)
    }

    // MARK: - Strut

    // CSS 2.1 §10.8.1: each line starts with a strut, a text without width in the font and line height of the block.
    // Quirks Mode §3.3: an old page has none. As in other browsers, its list items do.
    func strut(of block: LayoutID) -> InlineExtent {
        guard !holdsReplacedElement(block) else { return .none }
        let owner: NodeID = lineStyleOwner(of: block)
        guard inputs.mode == .standards || inputs.style(owner).layout.display == .listItem else { return .none }
        if case .text(let item)? = self[block: block].content.inlineItems.first, inputs.inheritedStyleOwner(item.run.node.id) == owner {
            return item.run.lineFont.extent
        }
        return lineExtent(of: owner, zoom: zoom(block))
    }

    // HTML §15.3.4: a line break is as tall as a text. In an old page it only counts on an empty line.
    func breakExtent(_ node: NodeID, in placement: InlinePlacement, isAlone: Bool) -> InlineExtent {
        let block: LayoutID = placement.parent
        guard isAlone || inputs.mode == .standards else { return .none }
        let owner: NodeID = inputs.inheritedStyleOwner(node)
        if owner == lineStyleOwner(of: block), !placement.strut.isNone { return placement.strut }
        return lineFont(of: owner, in: block).extent
    }

    func edgeExtent(_ node: NodeID, in block: LayoutID) -> InlineExtent {
        guard hasEdgeBeside(node) else { return .none }
        return lineFont(of: node, in: block).extent
    }

    // CSS Text 3 §4.1.1: a space between two pieces is text of the element around it.
    func spaceExtent(before index: Int, in placement: InlinePlacement) -> InlineExtent {
        let block: LayoutID = placement.parent
        guard let space: NodeID = space(before: index, in: self[block: block].content.inlineItems) else { return .none }
        if !placement.strut.isNone, inputs.inheritedStyleOwner(space) == lineStyleOwner(of: block) { return .none }
        return lineFont(of: space, in: block).extent
    }

    private func space(before index: Int, in items: [InlineItem]) -> NodeID? {
        for before: Int in stride(from: index - 1, through: 0, by: -1) {
            let spacing: InlineSpacing
            switch items[before] {
            case .boxEdge, .float, .absolute: continue
            case .lineBreak: return nil
            case .text(let item): spacing = item.spacing
            case .embed(_, let after), .box(_, let after): spacing = after
            }
            guard case .of(let node) = spacing.space else { return nil }
            if case .text(let item) = items[index], item.run.node.id == node { return nil }
            return node
        }
        return nil
    }

    // CSS 2.1 §9.4.2: an inline box without contents makes a line when it has a margin, padding or border beside it.
    private func hasEdgeBeside(_ node: NodeID) -> Bool {
        let box: BoxStyle = inputs.style(node).box
        let edges: EdgeInsets = inputs.mode == .standards ? box.outerEdges : box.paddingAndBorder
        return edges.left != 0 || edges.right != 0
    }
}
