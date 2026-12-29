import Foundation

// MARK: - FlexStyle

struct FlexStyle: Hashable {
    var flow: Flow
    var content: Content
    var flexibility: Flexibility
    var order: Int

    static let initial: FlexStyle = FlexStyle(
        flow: Flow(direction: .row, wrap: .nowrap),
        content: Content(justify: .normal, align: .normal),
        flexibility: Flexibility(grow: 0, shrink: 1, basis: .auto),
        order: 0
    )
}

// MARK: - Flow

extension FlexStyle {
    // CSS Flexbox 1 §5
    struct Flow: Hashable {
        var direction: Direction
        var wrap: Wrap
    }

    enum Direction: String {
        case row
        case rowReverse = "row-reverse"
        case column
        case columnReverse = "column-reverse"

        var isColumn: Bool {
            return self == .column || self == .columnReverse
        }

        var isReversed: Bool {
            return self == .rowReverse || self == .columnReverse
        }
    }

    enum Wrap: String {
        case nowrap
        case wrap
        case wrapReverse = "wrap-reverse"
    }
}

// MARK: - Content

extension FlexStyle {
    // CSS Flexbox 1 §8.2 and §8.4
    struct Content: Hashable {
        var justify: ContentAlignment
        var align: ContentAlignment
    }
}

// MARK: - Flexibility

extension FlexStyle {
    // CSS Flexbox 1 §7.2
    struct Flexibility: Hashable {
        var grow: CGFloat
        var shrink: CGFloat
        var basis: Basis
    }

    enum Basis: Hashable {
        case auto
        case content
        case zeroPercent
        case length(Length)
    }
}

// MARK: - Diff

extension FlexStyle {
    func matches(_ other: FlexStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .flexDirection: return flow.direction == other.flow.direction
        case .flexWrap: return flow.wrap == other.flow.wrap
        case .justifyContent: return content.justify == other.content.justify
        case .alignContent: return content.align == other.content.align
        case .flexGrow: return flexibility.grow == other.flexibility.grow
        case .flexShrink: return flexibility.shrink == other.flexibility.shrink
        case .flexBasis: return flexibility.basis == other.flexibility.basis
        case .order: return order == other.order
        default: return true
        }
    }
}
