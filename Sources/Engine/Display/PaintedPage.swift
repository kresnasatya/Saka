import Foundation

// MARK: - PaintedPage

struct PaintedPage {
    let ops: [DisplayOp]
    let window: PaintWindow
    let bottom: CGFloat
    let caches: [FrameID: PaintCacheStore]
}
