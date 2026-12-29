import Foundation

// MARK: - HTMLNumber

enum HTMLNumber {
    // HTML §2.3.4.2 "rules for parsing non-negative integers"
    static func nonNegativeInteger(_ text: String?) -> Int? {
        guard var rest: Substring = text?.drop(while: isSpace) else { return nil }
        let isNegative: Bool = rest.first == "-"
        if let sign: Character = rest.first, sign == "-" || sign == "+" { rest.removeFirst() }
        guard let number: Int = Int(rest.prefix(while: isDigit)) else { return nil }
        return isNegative && number != 0 ? nil : number
    }

    // HTML §2.3.4.3 "rules for parsing floating-point number values"
    static func floatingPoint(_ text: String?) -> Double? {
        guard let rest: Substring = text?.drop(while: isSpace) else { return nil }
        let number: Double? = Double(numberPrefix(of: rest))
        return number?.isFinite == true ? number : nil
    }

    // HTML §2.3.4.3 "valid floating-point number"
    static func isValidFloatingPoint(_ text: String) -> Bool {
        return !text.isEmpty && text.first != "+" && numberPrefix(of: Substring(text)) == text && floatingPoint(text) != nil
    }

    private static func numberPrefix(of text: Substring) -> Substring {
        var end: Substring = text
        if let sign: Character = end.first, sign == "-" || sign == "+" { end.removeFirst() }
        let whole: Substring = end
        end = end.drop(while: isDigit)
        let fraction: Substring = end.dropFirst().drop(while: isDigit)
        if end.first == ".", fraction.startIndex > end.index(after: end.startIndex) {
            end = fraction
        } else if end.startIndex == whole.startIndex {
            return ""
        }
        if end.first == "e" || end.first == "E" {
            var exponent: Substring = end.dropFirst()
            if exponent.first == "-" || exponent.first == "+" { exponent.removeFirst() }
            if exponent.first.map(isDigit) == true { end = exponent.drop(while: isDigit) }
        }
        return text[..<end.startIndex]
    }

    private static func isDigit(_ character: Character) -> Bool {
        return ("0"..."9").contains(character)
    }

    private static func isSpace(_ character: Character) -> Bool {
        return " \t\n\r\u{c}".contains(character) || character == "\r\n"
    }
}
