import Foundation

// MARK: - ItemCell

struct ItemCell: Equatable {
    var origin: Point
    var width: CGFloat
    var room: Room
    var stretchedHeight: CGFloat?

    // CSS Grid 1 §6.2 and CSS Flexbox 1 §9.7: a replaced element finds its own width in the area of
    // a grid, and takes the width that a flex box gives it.
    enum Room: Equatable {
        case area(CGFloat)
        case flexed(in: CGFloat)
    }
}
