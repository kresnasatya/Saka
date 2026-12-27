import Foundation

struct LayoutHit {
    let layout: LayoutID
    let dom: NodeID
}

// MARK: - HitStep

enum HitStep {
    case enter(LayoutID, Point)
    case leave(OpenHitBox)
}

struct OpenHitBox {
    let id: LayoutID
    let point: Point
    let inlineBoxes: [InlineBox]?
}
