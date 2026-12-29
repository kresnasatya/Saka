import Foundation

// MARK: - CalcExpression

struct CalcExpression {
    private static let deepestNesting: Int = 32

    private let bytes: [UInt8]
    private let units: RelativeLengths
    private var index: Int = 0
    private var depth: Int = 0

    static func isCalc(_ raw: String) -> Bool {
        return raw.prefix(5).lowercased() == "calc("
    }

    static func evaluate(_ raw: String, units: RelativeLengths) -> Length? {
        guard isCalc(raw) else { return nil }
        var expression: CalcExpression = CalcExpression(bytes: Array(raw.utf8), units: units)
        guard case .length(let length)? = expression.value(), expression.index == expression.bytes.count,
            length.px.isFinite, length.percent.isFinite
        else { return nil }
        return length
    }

    static func number(_ raw: String, units: RelativeLengths) -> CGFloat? {
        guard isCalc(raw) else { return nil }
        var expression: CalcExpression = CalcExpression(bytes: Array(raw.utf8), units: units)
        guard case .number(let number)? = expression.value(), expression.index == expression.bytes.count, number.isFinite else { return nil }
        return number
    }

    private init(bytes: [UInt8], units: RelativeLengths) {
        self.bytes = bytes
        self.units = units
    }

    // MARK: - Grammar

    private enum Value {
        case number(CGFloat)
        case length(Length)
    }

    // CSS Values 4 §10.1: "+" and "-" need whitespace on both sides.
    private mutating func sum() -> Value? {
        guard var total: Value = product() else { return nil }
        while true {
            let end: Int = index
            skipWhitespace()
            guard let sign: UInt8 = peek(), sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") else { return total }
            guard index > end else { return nil }
            index += 1
            guard skipWhitespace(), let next: Value = product(),
                let added: Value = Self.add(total, next, sign: sign == UInt8(ascii: "+") ? 1 : -1)
            else { return nil }
            total = added
        }
    }

    private mutating func product() -> Value? {
        guard var total: Value = value() else { return nil }
        while true {
            let end: Int = index
            skipWhitespace()
            guard let sign: UInt8 = peek(), sign == UInt8(ascii: "*") || sign == UInt8(ascii: "/") else {
                index = end
                return total
            }
            index += 1
            skipWhitespace()
            guard let next: Value = value(),
                let result: Value = sign == UInt8(ascii: "*") ? Self.multiply(total, next) : Self.divide(total, by: next)
            else { return nil }
            total = result
        }
    }

    private mutating func value() -> Value? {
        let start: Int = index
        while let byte: UInt8 = peek(), !Self.endsToken(byte) {
            let isSign: Bool = byte == UInt8(ascii: "+") || byte == UInt8(ascii: "-")
            if isSign, index > start, bytes[index - 1] | 0x20 != UInt8(ascii: "e") { break }
            index += 1
        }
        let token: String = String(decoding: bytes[start..<index], as: UTF8.self).lowercased()
        if peek() == UInt8(ascii: "("), token.isEmpty || token == "calc" {
            return group()
        }
        if let number: Double = Double(token) { return .number(CGFloat(number)) }
        if token.hasSuffix("%"), let percent: Double = Double(token.dropLast()) { return .length(.percent(CGFloat(percent))) }
        return units.px(token).map({ Value.length(.px($0)) })
    }

    private mutating func group() -> Value? {
        guard depth < Self.deepestNesting else { return nil }
        depth += 1
        index += 1
        skipWhitespace()
        guard let inner: Value = sum(), peek() == UInt8(ascii: ")") else { return nil }
        index += 1
        depth -= 1
        return inner
    }

    // MARK: - Arithmetic

    // CSS Values 4 §10.9: both sides of a sum have the same type, one side of a product
    // is a number, and so is every divisor.
    private static func add(_ left: Value, _ right: Value, sign: CGFloat) -> Value? {
        switch (left, right) {
        case (.number(let a), .number(let b)):
            return .number(a + sign * b)
        case (.length(let a), .length(let b)):
            return .length(Length(px: a.px + sign * b.px, percent: a.percent + sign * b.percent))
        default:
            return nil
        }
    }

    private static func multiply(_ left: Value, _ right: Value) -> Value? {
        switch (left, right) {
        case (.number(let a), .number(let b)):
            return .number(a * b)
        case (.length(let length), .number(let factor)), (.number(let factor), .length(let length)):
            return .length(Length(px: length.px * factor, percent: length.percent * factor))
        case (.length, .length):
            return nil
        }
    }

    private static func divide(_ left: Value, by right: Value) -> Value? {
        guard case .number(let divisor) = right, divisor != 0 else { return nil }
        return multiply(left, .number(1 / divisor))
    }

    // MARK: - Lexing

    private func peek() -> UInt8? {
        return index < bytes.count ? bytes[index] : nil
    }

    @discardableResult
    private mutating func skipWhitespace() -> Bool {
        let start: Int = index
        while let byte: UInt8 = peek(), Self.isWhitespace(byte) { index += 1 }
        return index > start
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        return byte == 0x20 || (0x09...0x0D).contains(byte)
    }

    private static func endsToken(_ byte: UInt8) -> Bool {
        return byte == UInt8(ascii: "(") || byte == UInt8(ascii: ")") || byte == UInt8(ascii: "*")
            || byte == UInt8(ascii: "/") || isWhitespace(byte)
    }
}
