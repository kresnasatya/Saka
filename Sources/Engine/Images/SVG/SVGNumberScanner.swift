import Foundation

// MARK: - SVGNumberScanner

struct SVGNumberScanner {
    private let bytes: [UInt8]
    private var index: Int = 0

    init(_ text: String) {
        self.bytes = Array(text.utf8)
    }

    var isAtEnd: Bool { index == bytes.count }

    var remainder: String { String(decoding: bytes[index...], as: UTF8.self) }

    var isAtNumber: Bool {
        guard let byte: UInt8 = peek() else { return false }
        return Self.isDigit(byte) || byte == UInt8(ascii: ".") || byte == UInt8(ascii: "-") || byte == UInt8(ascii: "+")
    }

    mutating func skipWhitespace() {
        while let byte: UInt8 = peek(), byte == 0x20 || (0x09...0x0D).contains(byte) && byte != 0x0B { index += 1 }
    }

    @discardableResult
    mutating func skipSeparator() -> Bool {
        skipWhitespace()
        guard peek() == UInt8(ascii: ",") else { return false }
        index += 1
        skipWhitespace()
        return true
    }

    mutating func byte() -> UInt8? {
        guard let byte: UInt8 = peek() else { return nil }
        index += 1
        return byte
    }

    mutating func number() -> CGFloat? {
        let start: Int = index
        skipSign()
        let hasWhole: Bool = skipDigits()
        let hasFraction: Bool = skipFraction()
        guard hasWhole || hasFraction else { return nil }
        skipExponent()
        guard let value: Double = Double(String(decoding: bytes[start..<index], as: UTF8.self)),
            abs(value) <= Double(Float.greatestFiniteMagnitude)
        else { return nil }
        return CGFloat(value)
    }

    // SVG 2 §9.3.9: an arc flag is a single "0" or "1", so the next value may follow directly.
    mutating func flag() -> Bool? {
        guard let byte: UInt8 = peek(), byte == UInt8(ascii: "0") || byte == UInt8(ascii: "1") else { return nil }
        index += 1
        return byte == UInt8(ascii: "1")
    }

    mutating func letters() -> String {
        let start: Int = index
        while let byte: UInt8 = peek(), (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte | 0x20) { index += 1 }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }

    // MARK: - Lexing

    private func peek(ahead offset: Int = 0) -> UInt8? {
        let position: Int = index + offset
        return position < bytes.count ? bytes[position] : nil
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private func hasDigit(ahead offset: Int) -> Bool {
        peek(ahead: offset).map({ Self.isDigit($0) }) ?? false
    }

    private mutating func skipSign() {
        if let byte: UInt8 = peek(), byte == UInt8(ascii: "+") || byte == UInt8(ascii: "-") { index += 1 }
    }

    private mutating func skipDigits() -> Bool {
        let start: Int = index
        while hasDigit(ahead: 0) { index += 1 }
        return index > start
    }

    private mutating func skipFraction() -> Bool {
        guard peek() == UInt8(ascii: "."), hasDigit(ahead: 1) else { return false }
        index += 1
        return skipDigits()
    }

    private mutating func skipExponent() {
        guard let byte: UInt8 = peek(), byte == UInt8(ascii: "e") || byte == UInt8(ascii: "E") else { return }
        let sign: UInt8? = peek(ahead: 1)
        let signLength: Int = sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") ? 1 : 0
        guard hasDigit(ahead: 1 + signLength) else { return }
        index += 1 + signLength
        _ = skipDigits()
    }
}
