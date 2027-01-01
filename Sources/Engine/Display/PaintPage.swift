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
    let epoch: UInt
    let margin: Size
    let usesForcedColors: Bool
}

// MARK: - PaintPages

struct PaintPages {
    let root: FrameID
    let all: [FrameID: PaintPage]
}
