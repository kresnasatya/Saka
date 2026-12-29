import Foundation

// MARK: - TextStyle

struct TextStyle: Hashable {
    var ink: Ink
    var font: Font
    var flow: Flow
    var list: ListStyle

    static let initial: TextStyle = TextStyle(
        ink: Ink(color: BrowserColor(red: 0, green: 0, blue: 0), visibility: .visible),
        font: Font(family: "serif", size: 16, style: .normal, weight: .normal),
        flow: Flow(whiteSpace: .normal, direction: .ltr, align: .start, lineHeight: .normal),
        list: .initial
    )
}

// MARK: - Ink

extension TextStyle {
    struct Ink: Hashable {
        var color: BrowserColor
        var visibility: Visibility
    }

    // CSS 2.1 §11.2
    enum Visibility: String {
        case visible
        case hidden
        case collapse
    }

    var color: BrowserColor {
        get { ink.color }
        set { ink.color = newValue }
    }

    var isVisible: Bool { ink.visibility == .visible }
}

// MARK: - Flow

extension TextStyle {
    struct Flow: Hashable {
        var whiteSpace: WhiteSpaceMode
        var direction: TextDirection
        var align: TextAlign
        var lineHeight: LineHeight
    }

    var whiteSpace: WhiteSpaceMode {
        get { return flow.whiteSpace }
        set { flow.whiteSpace = newValue }
    }

    var direction: TextDirection {
        get { return flow.direction }
        set { flow.direction = newValue }
    }

    var align: TextAlign {
        get { return flow.align }
        set { flow.align = newValue }
    }

    var lineHeight: LineHeight {
        get { return flow.lineHeight }
        set { flow.lineHeight = newValue }
    }
}

// MARK: - Property comparison

extension TextStyle {
    func matches(_ other: TextStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .color:
            return color == other.color
        case .visibility:
            return ink.visibility == other.ink.visibility
        case .fontFamily:
            return font.family == other.font.family
        case .fontSize:
            return font.size == other.font.size
        case .fontStyle:
            return font.style == other.font.style
        case .fontWeight:
            return font.weight == other.font.weight
        case .whiteSpace:
            return whiteSpace == other.whiteSpace
        case .direction:
            return direction == other.direction
        case .textAlign:
            return align == other.align
        case .lineHeight:
            return lineHeight == other.lineHeight
        case .listStyleType:
            return list.marker == other.list.marker
        case .listStylePosition:
            return list.position == other.list.position
        default:
            return true
        }
    }
}

// MARK: - Font

extension TextStyle {
    struct Font: Hashable {
        var family: String
        var size: CGFloat
        var style: TextStyle.Style
        var weight: TextStyle.Weight
    }

    enum Style: Hashable {
        case normal
        case italic
        case oblique

        init(css: String?) {
            switch css {
            case "italic": self = .italic
            case "oblique": self = .oblique
            default: self = .normal
            }
        }

        var browserFontStyle: String {
            switch self {
            case .normal: return "roman"
            case .italic: return "italic"
            case .oblique: return "oblique"
            }
        }
    }

    enum Weight: Hashable {
        case normal
        case bold
        case number(Int)

        init(css: String?) {
            switch css {
            case "bold": self = .bold
            case "normal": self = .normal
            case let value?:
                if let number = Int(value) {
                    self = .number(number)
                } else {
                    self = .normal
                }
            case nil: self = .normal
            }
        }

        var cssValue: String {
            switch self {
            case .normal: return "normal"
            case .bold: return "bold"
            case .number(let value): return String(value)
            }
        }
    }
}
