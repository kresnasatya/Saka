import Foundation

// MARK: - Frame text geometry

extension Frame {
    // CSSOM View §9: one rectangle for each line with a chosen character. An empty choice is a place between two characters.
    func textRects(of node: NodeID, in chosen: Range<Int>) -> [Rect] {
        guard dom.isConnected(node), let text: String = dom.text(node)?.text else { return [] }
        settleLayout()
        guard let laidOut: LaidOutDocument, let block: LayoutID = LayoutInvalidation.nearestBlock(dom.ref(node))?.id else { return [] }
        let tree: LayoutTree = laidOut.tree
        let offset: Point = laidOut.shownOffset(of: dom.ref(node))
        var source: RenderedTextSource = RenderedTextSource(text)
        let lines: [[TextPieceCarets]] = treeToList(tree, block).filter({ tree.isLine($0) }).map({ (line: LayoutID) -> [TextPieceCarets] in
            tree.textPieces(in: line, of: node).map({ TextPieceCarets($0, places: source.places(of: $0.string)) })
        })
        let rects: [Rect] = chosen.isEmpty
            ? TextPieceCarets.caret(at: chosen.lowerBound, in: lines.flatMap({ $0 })).map({ [$0] }) ?? []
            : lines.compactMap({ (pieces: [TextPieceCarets]) -> Rect? in
                let parts: [Rect] = pieces.compactMap({ $0.rect(of: chosen) })
                return parts.first.map({ parts.dropFirst().reduce($0, { $0.union($1) }) })
            })
        return rects.map({ $0.translated(dx: offset.x, dy: offset.y - scroll) })
    }
}

// MARK: - TextPieceCarets

struct TextPieceCarets {
    private let rect: Rect
    private let carets: [CGFloat]
    private let places: [Range<Int>]

    init(_ piece: LayoutTextPiece, places: [Range<Int>]) {
        self.rect = piece.rect
        self.carets = piece.font.caretOffsets(piece.string)
        self.places = places
    }

    func rect(of chosen: Range<Int>) -> Rect? {
        guard let first: Int = places.firstIndex(where: { $0.overlaps(chosen) }), let last: Int = places.lastIndex(where: { $0.overlaps(chosen) }) else { return nil }
        return Rect(left: rect.left + carets[first], top: rect.top, right: rect.left + carets[last + 1], bottom: rect.bottom)
    }

    static func caret(at offset: Int, in pieces: [TextPieceCarets]) -> Rect? {
        let edges: [(place: Range<Int>, piece: TextPieceCarets, index: Int)] = pieces.flatMap({ (piece: TextPieceCarets) -> [(place: Range<Int>, piece: TextPieceCarets, index: Int)] in
            piece.places.enumerated().map({ (place: $0.element, piece: piece, index: $0.offset) })
        })
        if let same = edges.first(where: { $0.place.lowerBound == offset }) { return same.piece.caret(same.index) }
        if let before = edges.last(where: { $0.place.upperBound == offset }) { return before.piece.caret(before.index + 1) }
        if let next = edges.first(where: { $0.place.upperBound > offset }) { return next.piece.caret(next.index) }
        return edges.last.map({ $0.piece.caret($0.index + 1) })
    }

    private func caret(_ index: Int) -> Rect {
        return Rect(left: rect.left + carets[index], top: rect.top, right: rect.left + carets[index], bottom: rect.bottom)
    }
}
