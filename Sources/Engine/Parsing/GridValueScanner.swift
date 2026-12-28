import Foundation

// MARK: - GridValueScanner

enum GridValueScanner {
    // CSS Syntax 3 §4.3.2: a comment separates the values beside it and means nothing else.
    static func normalized(_ raw: String) -> String {
        if raw.utf8.allSatisfy(isPlain) { return raw }
        var text: String = raw
        while let open: Range<String.Index> = text.range(of: "/*") {
            let end: String.Index = text.range(of: "*/", range: open.upperBound..<text.endIndex)?.upperBound ?? text.endIndex
            text.replaceSubrange(open.lowerBound..<end, with: " ")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func isPlain(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: "%"): return true
        default: return false
        }
    }

    static func components(_ value: String) -> [String]? {
        var parts: [String] = []
        var current: String = ""
        var depth: Int = 0
        for character: Character in value {
            if depth == 0, character.isWhitespace {
                if !current.isEmpty { parts.append(current) }
                current = ""
                continue
            }
            current.append(character)
            if character == "(" {
                depth += 1
            } else if character == ")" {
                depth -= 1
                guard depth >= 0 else { return nil }
                if depth == 0 {
                    parts.append(current)
                    current = ""
                }
            }
        }
        guard depth == 0 else { return nil }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    static func integer(_ token: String) -> Int? {
        let isNegative: Bool = token.hasPrefix("-")
        let digits: Substring = isNegative || token.hasPrefix("+") ? token.dropFirst() : token[...]
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let size: Int = Int(digits) ?? Int.max
        return isNegative ? -size : size
    }
}
