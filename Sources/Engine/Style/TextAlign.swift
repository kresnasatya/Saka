import Foundation

// MARK: - TextAlign

// CSS Text 3 §6.1. Saka lays justified text out like "start".
enum TextAlign: String {
    case start
    case end
    case left
    case right
    case center
    case justify
    case blocksLeft = "-webkit-left"
    case blocksRight = "-webkit-right"
    case blocksCenter = "-webkit-center"

    // HTML §15.3.3 "align descendants": these come from old attributes, move tables too, and end at a table.
    var movesBlocks: Bool {
        return self == .blocksLeft || self == .blocksRight || self == .blocksCenter
    }

    // How much of the free space of a line is to the left of its content.
    func leftShare(in direction: TextDirection) -> CGFloat {
        switch self {
        case .left, .blocksLeft: return 0
        case .right, .blocksRight: return 1
        case .center, .blocksCenter: return 0.5
        case .start, .justify: return direction == .rtl ? 1 : 0
        case .end: return direction == .rtl ? 0 : 1
        }
    }
}
