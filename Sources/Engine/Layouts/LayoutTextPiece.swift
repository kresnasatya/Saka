import Foundation

// MARK: - LayoutTextPiece

struct LayoutTextPiece {
    let string: String
    let font: BrowserFont
    let rect: Rect
}

extension LayoutTree {
    func textPieces(in line: LayoutID, of node: NodeID) -> [LayoutTextPiece] {
        guard let boxes: [InlineBox] = currentInlineBoxes(line) else {
            return childrenIDs(of: line).filter({ isText($0) && domID(of: $0) == node }).map({ LayoutTextPiece(string: textString($0), font: font($0), rect: selfRect($0)) })
        }
        return boxes.filter({ $0.dom == node }).map({ (box: InlineBox) -> LayoutTextPiece in
            let top: CGFloat = y(line) + box.geometry.y
            let rect: Rect = Rect(left: box.geometry.x, top: top, right: box.geometry.x + box.geometry.width, bottom: top + box.text.font.linespace)
            return LayoutTextPiece(string: inlineText(box), font: box.text.font, rect: rect)
        })
    }
}
