import Foundation

enum WhiteSpaceMode: Hashable {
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

// MARK: - Preserved spaces

extension WhiteSpaceMode {
    // CSS Text 3 §4.1.1: a line may break behind a run of preserved spaces, so every piece keeps the run after it.
    func pieces(of line: String) -> [Substring] {
        guard self == .preWrap else { return line.isEmpty ? [] : [Substring(line)] }
        var pieces: [Substring] = []
        var start: String.Index = line.startIndex
        var afterSpace: Bool = false
        for index: String.Index in line.indices {
            let isSpace: Bool = line[index].separatesWords
            if afterSpace, !isSpace {
                pieces.append(line[start..<index])
                start = index
            }
            afterSpace = isSpace
        }
        if start < line.endIndex { pieces.append(line[start...]) }
        return pieces
    }

    func endsInBreak(_ piece: some StringProtocol) -> Bool {
        return self == .preWrap && piece.last?.separatesWords == true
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
