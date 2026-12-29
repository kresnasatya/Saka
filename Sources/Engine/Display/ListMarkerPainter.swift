import Foundation

// MARK: - ListMarkerPainter

@MainActor
struct ListMarkerPainter {
    private static let space: CGFloat = 8

    let tree: LayoutTree
    let item: LayoutID
    let color: BrowserColor

    // CSS Lists 3 §3.5: an outside marker belongs to the item, and is cut off with everything outside of its box.
    static func hasMarker(_ style: ComputedStyle) -> Bool {
        return style.text.list.marker != .none && (style.layout.overflow == .visible || style.layout.overflow == .auto)
    }

    func emit(number: Int, into items: inout [DisplayOp]) {
        let style: TextStyle = tree.domRef(item).style.computed.text
        let zoom: CGFloat = tree.zoom(item)
        let font: BrowserFont = tree.fontFor(item, zoom: zoom)
        let baseline: CGFloat = firstLine.map({ tree.y($0) + tree.ascent($0) }) ?? tree.y(item) + font.ascent
        if let text: String = style.list.marker.text(for: number).map({ style.direction == .rtl ? ".\($0)" : "\($0)." }) {
            let span: AxisSpan = place(font.measure(text), gap: font.spaceWidth, style.direction)
            let top: CGFloat = baseline - font.ascent
            items.append(.text(text: text, font: font, color: color, rect: Rect(left: span.start, top: top, right: span.end, bottom: top + font.linespace)))
            return
        }
        let size: CGFloat = (font.ascent * 2 / 3 + 1) / 2
        let span: AxisSpan = place(size, gap: Self.space * zoom + font.ascent * 2 / 3 - size, style.direction)
        let top: CGFloat = baseline - font.ascent / 2
        emitShape(Rect(left: span.start, top: top, right: span.end, bottom: top + size), style.list.marker, into: &items)
    }

    private func emitShape(_ rect: Rect, _ marker: ListStyle.Marker, into items: inout [DisplayOp]) {
        let width: CGFloat = rect.right - rect.left
        let line: CGFloat = min(width / 2, tree.zoom(item))
        switch marker {
        case .square: items.append(.rect(rect: rect, color: color))
        case .circle:
            let inner: Rect = rect.inset(by: EdgeInsets(top: line, right: line, bottom: line, left: line))
            items.append(.ring(
                outer: ClipShape(rect: rect, radii: .uniform(.px(width / 2))),
                inner: ClipShape(rect: inner, radii: .uniform(.px(width / 2 - line))),
                color: color
            ))
        default: items.append(.rrect(rect: rect, radii: .uniform(.px(width / 2)), color: color))
        }
    }

    private func place(_ width: CGFloat, gap: CGFloat, _ direction: TextDirection) -> AxisSpan {
        let box: Rect = tree.selfRect(item)
        return AxisSpan(start: direction == .rtl ? box.right + gap : box.left - gap - width, length: width)
    }

    private var firstLine: LayoutID? {
        var pending: [LayoutID] = tree.childrenIDs(of: item).reversed()
        while let box: LayoutID = pending.popLast() {
            if tree.isLine(box) { return box }
            guard tree.isBlock(box), !tree.isOutOfFlow(box), tree.blockFloating(box).side == .none else { continue }
            pending.append(contentsOf: tree.childrenIDs(of: box).reversed())
        }
        return nil
    }
}
