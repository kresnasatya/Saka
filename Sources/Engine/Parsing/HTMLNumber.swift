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

    static func isDigit(_ character: Character) -> Bool {
        return ("0"..."9").contains(character)
    }

    private static func isSpace(_ character: Character) -> Bool {
        return " \t\n\r\u{c}".contains(character) || character == "\r\n"
    }
}
