import Foundation

// MARK: - ItemCell

struct ItemCell: Equatable {
    var origin: Point
    var width: CGFloat
    var room: Room
    var height: Height

    // CSS Grid 1 §6.2 and CSS Flexbox 1 §9.7: a replaced element finds its own width in the area of
    // a grid, and takes the width that a flex box gives it.
    enum Room: Equatable {
        case area(CGFloat)
        case flexed(in: CGFloat)
    }

    // CSS Flexbox 1 §9.4 and §9.7: a stretched height gives way to a written one, and the height that a
    // column shares out does not.
    enum Height: Equatable {
        case own
        case stretched(CGFloat)
        case flexed(CGFloat)
        // CSS 2.1 §17.5.3: a cell is as tall as its row, and its content starts below the inset.
        case cell(CGFloat, inset: CGFloat)

        func inset(by margin: CGFloat) -> Height {
            switch self {
            case .own: return .own
            case .stretched(let outer): return .stretched(outer - margin)
            case .flexed(let outer): return .flexed(outer - margin)
            case .cell(let outer, let inset): return .cell(outer - margin, inset: inset)
            }
        }
    }

    var inset: CGFloat {
        if case .cell(_, let inset) = height { return inset }
        return 0
    }
}
