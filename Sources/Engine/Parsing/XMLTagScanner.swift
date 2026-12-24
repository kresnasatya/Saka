import Foundation

// MARK: - XMLTag

enum XMLTag: Equatable {
    case start(name: String, attributes: [String: String])
    case end
}

// MARK: - XMLTagScanner

struct XMLTagScanner {
    struct Malformed: Error {}

    private let bytes: [UInt8]
    private var index: Int = 0
    private var openNames: [Range<Int>] = []
    private var closesAtOnce: Bool = false

    init(_ data: Data) {
        self.bytes = [UInt8](data)
    }

    mutating func next() throws -> XMLTag? {
        if closesAtOnce {
            closesAtOnce = false
            return closeInnermost()
        }
        while let open: Int = bytes[index...].firstIndex(of: UInt8(ascii: "<")) {
            index = open
            if starts(with: "<!--") {
                try skip(past: "-->")
            } else if starts(with: "<![CDATA[") {
                try skip(past: "]]>")
            } else if starts(with: "<?") {
                try skip(past: "?>")
            } else if starts(with: "<!") {
                try skipDoctype()
            } else if starts(with: "</") {
                return try endTag()
            } else {
                return try startTag()
            }
        }
        guard openNames.isEmpty else { throw Malformed() }
        return nil
    }

    mutating func characterData() throws -> String {
        guard !closesAtOnce else { return "" }
        var data: String = ""
        while let open: Int = bytes[index...].firstIndex(of: UInt8(ascii: "<")) {
            data += Self.decodingReferences(in: text(index..<open))
            index = open
            if starts(with: "<![CDATA[") {
                let start: Int = index + 9
                try skip(past: "]]>")
                data += text(start..<(index - 3))
            } else if starts(with: "<!--") {
                try skip(past: "-->")
            } else {
                return data
            }
        }
        throw Malformed()
    }

    // MARK: - Tags

    private mutating func startTag() throws -> XMLTag {
        index += 1
        let nameRange: Range<Int> = try name()
        var attributes: [String: String] = [:]
        while true {
            skipWhitespace()
            guard index < bytes.count else { throw Malformed() }
            if bytes[index] == UInt8(ascii: ">") {
                index += 1
                break
            }
            if bytes[index] == UInt8(ascii: "/") {
                guard starts(with: "/>") else { throw Malformed() }
                index += 2
                closesAtOnce = true
                break
            }
            let attribute: String = text(try name())
            skipWhitespace()
            try expect(UInt8(ascii: "="))
            skipWhitespace()
            attributes[attribute] = Self.decodingReferences(in: text(try quoted()))
        }
        openNames.append(nameRange)
        return .start(name: text(nameRange), attributes: attributes)
    }

    private mutating func endTag() throws -> XMLTag {
        index += 2
        let nameRange: Range<Int> = try name()
        skipWhitespace()
        try expect(UInt8(ascii: ">"))
        guard let open: Range<Int> = openNames.last, bytes[open] == bytes[nameRange] else { throw Malformed() }
        return closeInnermost()
    }

    private mutating func closeInnermost() -> XMLTag {
        openNames.removeLast()
        if openNames.isEmpty { index = bytes.count }
        return .end
    }

    private mutating func skipDoctype() throws {
        index += 2
        var depth: Int = 0
        while index < bytes.count {
            if starts(with: "<!--") {
                try skip(past: "-->")
                continue
            }
            switch bytes[index] {
            case UInt8(ascii: "\""), UInt8(ascii: "'"):
                _ = try quoted()
                continue
            case UInt8(ascii: "["):
                depth += 1
            case UInt8(ascii: "]"):
                depth -= 1
            case UInt8(ascii: ">") where depth == 0:
                index += 1
                return
            default:
                break
            }
            index += 1
        }
        throw Malformed()
    }

    // MARK: - Tokens

    private mutating func name() throws -> Range<Int> {
        let start: Int = index
        while index < bytes.count, !Self.endsName(bytes[index]) { index += 1 }
        guard index > start else { throw Malformed() }
        return start..<index
    }

    private mutating func quoted() throws -> Range<Int> {
        guard index < bytes.count else { throw Malformed() }
        let quote: UInt8 = bytes[index]
        guard quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") else { throw Malformed() }
        let start: Int = index + 1
        guard let end: Int = bytes[start...].firstIndex(of: quote) else { throw Malformed() }
        index = end + 1
        return start..<end
    }

    private mutating func expect(_ byte: UInt8) throws {
        guard index < bytes.count, bytes[index] == byte else { throw Malformed() }
        index += 1
    }

    private mutating func skip(past terminator: StaticString) throws {
        while index < bytes.count {
            if starts(with: terminator) {
                index += terminator.utf8CodeUnitCount
                return
            }
            index += 1
        }
        throw Malformed()
    }

    private mutating func skipWhitespace() {
        while index < bytes.count, Self.isWhitespace(bytes[index]) { index += 1 }
    }

    private func starts(with prefix: StaticString) -> Bool {
        let count: Int = prefix.utf8CodeUnitCount
        guard bytes.count - index >= count else { return false }
        return prefix.withUTF8Buffer({ (expected: UnsafeBufferPointer<UInt8>) -> Bool in
            bytes[index..<(index + count)].elementsEqual(expected)
        })
    }

    private func text(_ range: Range<Int>) -> String {
        String(decoding: bytes[range], as: UTF8.self)
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    private static func endsName(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "="), UInt8(ascii: "/"), UInt8(ascii: ">"), UInt8(ascii: "<"), UInt8(ascii: "\""), UInt8(ascii: "'"):
            return true
        default:
            return isWhitespace(byte)
        }
    }

    // MARK: - References

    private static func decodingReferences(in value: String) -> String {
        guard value.utf8.contains(UInt8(ascii: "&")) else { return value }
        var decoded: String = ""
        var rest: Substring = value[...]
        while let ampersand: String.Index = rest.firstIndex(of: "&") {
            decoded += rest[..<ampersand]
            rest = rest[ampersand...]
            guard let semicolon: String.Index = rest.firstIndex(of: ";"),
                let character: Character = character(named: rest[rest.index(after: ampersand)..<semicolon])
            else {
                decoded.append("&")
                rest = rest.dropFirst()
                continue
            }
            decoded.append(character)
            rest = rest[rest.index(after: semicolon)...]
        }
        return decoded + rest
    }

    private static func character(named name: Substring) -> Character? {
        switch name {
        case "lt": return "<"
        case "gt": return ">"
        case "amp": return "&"
        case "quot": return "\""
        case "apos": return "'"
        default:
            guard name.hasPrefix("#") else { return nil }
            let isHex: Bool = name.hasPrefix("#x")
            guard let code: UInt32 = UInt32(name.dropFirst(isHex ? 2 : 1), radix: isHex ? 16 : 10),
                let scalar: Unicode.Scalar = Unicode.Scalar(code)
            else { return nil }
            return Character(scalar)
        }
    }
}
