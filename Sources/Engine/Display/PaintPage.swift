import Foundation

// MARK: - PaintPage

struct PaintPage {
    let document: PaintDocument
    let tree: LayoutTree
    let view: PaintView
}

// MARK: - PaintView

struct PaintView {
    let scroll: CGFloat
    var epoch: UInt
    let place: PaintPlaceOnPage
    let usesForcedColors: Bool
}

// MARK: - PaintPlaceOnPage

struct PaintPlaceOnPage {
    let size: Size
    let margin: Size
}

// MARK: - PaintPages

struct PaintPages {
    let root: FrameID
    let all: [FrameID: PaintPage]
}
