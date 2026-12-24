import Foundation

enum WhiteSpaceMode: Equatable {
    case normal
    case nowrap
    case pre
    case preWrap
    case preLine

    init(cssValue: String?) {
        switch cssValue ?? "normal" {
            case "pre": self = .pre
            case "nowrap": self = .nowrap
            case "pre-wrap": self = .preWrap
            case "pre-line": self = .preLine
            default: self = .normal
        }
    }

    var keepSpaces: Bool {
        self == .pre || self == .preWrap
    }

    var keepsNewlines: Bool {
        self == .pre || self == .preWrap || self == .preLine
    }

    var wraps: Bool {
        self == .normal || self == .preWrap || self == .preLine
    }
}

// MARK: - Spaces

extension Character {
    // CSS Text 3 §4: a no-break space is not a white space character, so it neither
    // collapses nor ends a line. The others are U+2007 and U+202F.
    var separatesWords: Bool {
        return isWhitespace && self != "\u{A0}" && self != "\u{2007}" && self != "\u{202F}"
    }
}
