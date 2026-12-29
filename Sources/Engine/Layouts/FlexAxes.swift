import Foundation

// MARK: - FlexAxes

// CSS Flexbox 1 §5.1 and §5.2
struct FlexAxes {
    let isColumn: Bool
    let wraps: Bool
    let main: FlexAxis
    let cross: FlexAxis

    init(_ style: ComputedStyle) {
        let flow: FlexStyle.Flow = style.layout.items.flex.flow
        let isRightToLeft: Bool = style.text.direction == .rtl
        let turnsItems: Bool = flow.direction.isReversed
        let turnsLines: Bool = flow.wrap == .wrapReverse
        self.isColumn = flow.direction.isColumn
        self.wraps = flow.wrap != .nowrap
        self.main = FlexAxis(isReversed: turnsItems, isMirrored: turnsItems != (!isColumn && isRightToLeft))
        self.cross = FlexAxis(isReversed: turnsLines, isMirrored: turnsLines != (isColumn && isRightToLeft))
    }

    // CSS Box Alignment 3 §4.1: "left" and "right" count as the start down a column.
    func justified(_ alignment: ContentAlignment) -> ContentAlignment {
        return isColumn && alignment.isHorizontal ? .start : alignment
    }
}

// MARK: - FlexAxis

struct FlexAxis {
    let isReversed: Bool
    let isMirrored: Bool

    // CSS Box Alignment 3 §4.1: "start" and "end" follow the text, and not the direction of the flex box.
    func aligned(_ alignment: ContentAlignment) -> ContentAlignment {
        guard isReversed else { return alignment }
        switch alignment {
        case .start: return .end
        case .end: return .start
        default: return alignment
        }
    }

    func aligned(_ alignment: ItemAlignment) -> ItemAlignment {
        guard isReversed else { return alignment }
        switch alignment {
        case .start, .selfStart: return .end
        case .end, .selfEnd: return .start
        default: return alignment
        }
    }

    func margins(_ pair: AutoMarginPair) -> AutoMarginPair {
        return isMirrored ? AutoMarginPair(start: pair.end, end: pair.start) : pair
    }

    func place(_ start: CGFloat, _ length: CGFloat, in space: CGFloat) -> CGFloat {
        return isMirrored ? space - start - length : start
    }
}
