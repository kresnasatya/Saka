import Foundation

// MARK: - TextStyle

struct TextStyle: Hashable {
    var ink: Ink
    var font: Font
    var whiteSpace: WhiteSpaceMode
    var direction: TextDirection

    static let initial: TextStyle = TextStyle(
        ink: Ink(color: BrowserColor(red: 0, green: 0, blue: 0), visibility: .visible),
        font: Font(family: "serif", size: 16, style: .normal, weight: .normal),
        whiteSpace: .normal,
        direction: .ltr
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
