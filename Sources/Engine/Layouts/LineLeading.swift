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
        return !inputs.isQuirky || inputs.style(node).box.paddingAndBorder.horizontal != 0
    }
}
