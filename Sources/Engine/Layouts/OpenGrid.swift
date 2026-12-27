import Foundation

// MARK: - OpenGrid

struct OpenGrid {
    enum Step {
        case outOfFlow([LayoutID])
        case measuring(GridPass, order: [Int], cursor: GridRowCursor)
        case settling(GridPass, rows: GridTracks, contentHeight: CGFloat)
    }

    let id: LayoutID
    private(set) var next: Int = 0
    var step: Step

    init(id: LayoutID, outOfFlow: [LayoutID]) {
        self.id = id
        self.step = .outOfFlow(outOfFlow)
    }

    var contentHeight: CGFloat? {
        guard case .settling(_, _, let height) = step else { return nil }
        return height
    }

    mutating func popIndex(below count: Int) -> Int? {
        guard next < count else { return nil }
        defer { next += 1 }
        return next
    }

    mutating func start(_ step: Step) {
        self.step = step
        next = 0
    }
}

// MARK: - Parts

struct GridPass {
    let items: [LayoutID]
    let placement: GridPlacement
    let height: CGFloat?
    let rowGap: CGFloat
}

struct GridRowCursor {
    private(set) var top: CGFloat = 0
    private var row: Int = 0
    private var height: CGFloat = 0

    mutating func enter(_ next: Int, gap: CGFloat) {
        guard next > row else { return }
        top += height + gap * CGFloat(next - row)
        row = next
        height = 0
    }

    mutating func grow(to itemHeight: CGFloat) {
        height = max(height, itemHeight)
    }
}
