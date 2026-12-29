// MARK: - EmailAddress

// HTML §4.10.5.1.5
enum EmailAddress {
    static func isValid(_ text: some StringProtocol) -> Bool {
        let parts: [Substring] = Substring(text).split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[0].utf8.allSatisfy(isNameCharacter) else { return false }
        return parts[1].split(separator: ".", omittingEmptySubsequences: false).allSatisfy(isLabel)
    }

    // HTML §4.10.5.1.5 "valid email address list"
    static func isValidList(_ text: String) -> Bool {
        if text.allSatisfy({ $0.isWhitespace }) { return true }
        return text.split(separator: ",", omittingEmptySubsequences: false).allSatisfy({ isValid($0.trimmed()) })
    }

    private static func isLabel(_ label: Substring) -> Bool {
        guard let first: UInt8 = label.utf8.first, let last: UInt8 = label.utf8.last, label.utf8.count <= 63 else { return false }
        return isLetterOrDigit(first) && isLetterOrDigit(last) && label.utf8.allSatisfy({ isLetterOrDigit($0) || $0 == UInt8(ascii: "-") })
    }

    private static func isNameCharacter(_ byte: UInt8) -> Bool {
        return isLetterOrDigit(byte) || ".!#$%&'*+/=?^_`{|}~-".utf8.contains(byte)
    }

    private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"): return true
        default: return false
        }
    }
}

extension Substring {
    // Infra §4.7 "strip leading and trailing ASCII whitespace"
    func trimmed() -> Substring {
        let isSpace: (Character) -> Bool = { " \t\n\r\u{c}".contains($0) || $0 == "\r\n" }
        guard let last: Index = lastIndex(where: { !isSpace($0) }) else { return self[endIndex...] }
        return self[...last].drop(while: isSpace)
    }
}
