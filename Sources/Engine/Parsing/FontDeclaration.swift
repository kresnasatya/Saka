import Foundation

// MARK: - FontDeclaration

// CSS Fonts 4 §2.7
enum FontDeclaration {
    private static let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)
    private static let styles: Set<String> = ["italic", "oblique"]
    private static let weights: Set<String> = ["bold", "bolder", "lighter"]
    private static let unread: Set<String> = [
        "normal", "small-caps", "ultra-condensed", "extra-condensed", "condensed", "semi-condensed",
        "semi-expanded", "expanded", "extra-expanded", "ultra-expanded",
    ]
    private static let sizes: Set<String> = [
        "xx-small", "x-small", "small", "medium", "large", "x-large", "xx-large", "xxx-large", "larger", "smaller",
    ]
    private static let absoluteUnits: [String] = ["cm", "mm", "in", "pt", "pc", "q"]

    static let shorthand: String = "font"
    static let lineHeight: String = "line-height"
    static let names: Set<String> = [shorthand, lineHeight]
    static let longhandNames: [String] = ["font-style", "font-weight", "font-size", lineHeight, "font-family"]

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        guard WideKeyword(raw) == nil else {
            return Dictionary(uniqueKeysWithValues: (name == shorthand ? longhandNames : [name]).map({ ($0, raw) }))
        }
        if name == shorthand { return font(raw) }
        return LineHeight(css: raw, units: units) == nil ? nil : [name: raw]
    }

    // CSS Conditional 3 §6.1: Saka reads a line height, but does not lay out lines with it.
    static func supports(_ name: String, _ value: String) -> Bool {
        return LineHeight(css: value, units: units) == .normal
    }

    private static func font(_ raw: String) -> [String: String]? {
        var rest: Substring = raw[...]
        // CSS Fonts 4 §2.7: every part that is left out is set to its initial value.
        var found: [String: String] = ["font-style": "normal", "font-weight": "normal", lineHeight: "normal"]
        var word: String = nextWord(&rest)
        while !isSize(word) {
            if styles.contains(word) {
                found["font-style"] = word
            } else if weights.contains(word) || Int(word).map({ (1...1000).contains($0) }) == true {
                found["font-weight"] = word
            } else if !unread.contains(word) {
                return nil
            }
            word = nextWord(&rest)
        }
        found["font-size"] = word
        rest = rest.drop(while: \.isWhitespace)
        if rest.first == "/" {
            rest = rest.dropFirst()
            let height: String = nextWord(&rest)
            guard LineHeight(css: height, units: units) != nil else { return nil }
            found[lineHeight] = height
        }
        let family: String = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !family.isEmpty, family.first != ",", family.last != ",", family.first != "/" else { return nil }
        found["font-family"] = family
        return found
    }

    private static func isSize(_ word: String) -> Bool {
        if sizes.contains(word) || units.positiveLength(word) != nil { return true }
        return absoluteUnits.contains(where: { word.hasSuffix($0) && FlexDeclaration.factor(String(word.dropLast($0.count))) != nil })
    }

    private static func nextWord(_ rest: inout Substring) -> String {
        rest = rest.drop(while: \.isWhitespace)
        var depth: Int = 0
        let end: Substring.Index =
            rest.firstIndex(where: { (character: Character) -> Bool in
                if character == "(" { depth += 1 }
                if character == ")" { depth -= 1 }
                return depth == 0 && (character.isWhitespace || character == "/")
            }) ?? rest.endIndex
        let word: String = rest[..<end].lowercased()
        rest = rest[end...]
        return word
    }
}
