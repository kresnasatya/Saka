import Foundation

// MARK: - CharacterReferences

enum CharacterReferences {
    private static let replacement: Unicode.Scalar = "\u{FFFD}"
    private static let pastLastCodePoint: UInt32 = 0x110000

    static func decode(_ text: String, inAttribute: Bool) -> String {
        guard text.utf8.contains(UInt8(ascii: "&")) else { return text }
        let bytes: [UInt8] = Array(text.utf8)
        var decoded: [UInt8] = []
        decoded.reserveCapacity(bytes.count)
        var index: Int = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "&"),
                let reference: Reference = numeric(bytes, at: index) ?? named(bytes, at: index, inAttribute: inAttribute)
            {
                decoded.append(contentsOf: reference.text.utf8)
                index = reference.end
            } else {
                decoded.append(bytes[index])
                index += 1
            }
        }
        return String(decoding: decoded, as: UTF8.self)
    }

    private struct Reference {
        let text: String
        let end: Int
    }

    // MARK: - Named

    // HTML §13.2.5.78: the longest name in the table wins. In an attribute, a name without a
    // semicolon stays as written before "=" or a letter or digit, as in "?a=1&copy=2".
    private static func named(_ bytes: [UInt8], at start: Int, inAttribute: Bool) -> Reference? {
        let nameStart: Int = start + 1
        var end: Int = nameStart
        while end < bytes.count, end - nameStart < longestName, isAlphanumeric(bytes[end]) { end += 1 }
        guard end > nameStart else { return nil }
        if end < bytes.count, bytes[end] == UInt8(ascii: ";"),
            let text: String = names[String(decoding: bytes[nameStart...end], as: UTF8.self)]
        {
            return Reference(text: text, end: end + 1)
        }
        end = min(end, nameStart + longestLooseName)
        while end > nameStart {
            if let text: String = names[String(decoding: bytes[nameStart..<end], as: UTF8.self)] {
                let next: UInt8? = end < bytes.count ? bytes[end] : nil
                let continues: Bool = next.map({ $0 == UInt8(ascii: "=") || isAlphanumeric($0) }) ?? false
                return inAttribute && continues ? nil : Reference(text: text, end: end)
            }
            end -= 1
        }
        return nil
    }

    private static let names: [String: String] = load()
    private static let longestName: Int = names.keys.map(\.utf8.count).max() ?? 0
    private static let longestLooseName: Int = names.keys.filter({ !$0.hasSuffix(";") }).map(\.utf8.count).max() ?? 0

    private static func load() -> [String: String] {
        guard let url: URL = EngineResources.bundle.url(forResource: "html-entities", withExtension: "txt"),
            let text: String = try? String(contentsOf: url, encoding: .utf8)
        else {
            fatalError("html-entities.txt missing from bundle")
        }
        var names: [String: String] = [:]
        for line: Substring in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let fields: [Substring] = line.split(separator: " ")
            var characters: String.UnicodeScalarView = String.UnicodeScalarView()
            characters.append(contentsOf: fields.dropFirst().compactMap({ UInt32($0, radix: 16).flatMap(Unicode.Scalar.init) }))
            names[String(fields[0])] = String(characters)
        }
        return names
    }

    // MARK: - Numeric

    private static func numeric(_ bytes: [UInt8], at start: Int) -> Reference? {
        var index: Int = start + 1
        guard index < bytes.count, bytes[index] == UInt8(ascii: "#") else { return nil }
        index += 1
        let isHex: Bool = index < bytes.count && bytes[index] | 0x20 == UInt8(ascii: "x")
        if isHex { index += 1 }
        let digits: Int = index
        var code: UInt32 = 0
        while index < bytes.count, let digit: UInt32 = digit(bytes[index], isHex: isHex) {
            code = min(code * (isHex ? 16 : 10) + digit, pastLastCodePoint)
            index += 1
        }
        guard index > digits else { return nil }
        if index < bytes.count, bytes[index] == UInt8(ascii: ";") { index += 1 }
        return Reference(text: String(Character(scalar(for: code))), end: index)
    }

    // HTML §13.2.5.84: zero, surrogates, and values past U+10FFFF become U+FFFD, and the
    // values 0x80 to 0x9F stand for windows-1252 characters.
    private static func scalar(for code: UInt32) -> Unicode.Scalar {
        guard code != 0, let scalar: Unicode.Scalar = Unicode.Scalar(code) else { return replacement }
        guard (0x80...0x9F).contains(code) else { return scalar }
        return windows1252[Int(code) - 0x80].flatMap(Unicode.Scalar.init) ?? scalar
    }

    private static let windows1252: [UInt32?] = [
        0x20AC, nil, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, nil, 0x017D, nil,
        nil, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, nil, 0x017E, 0x0178,
    ]

    // MARK: - Bytes

    private static func isAlphanumeric(_ byte: UInt8) -> Bool {
        return digit(byte, isHex: false) != nil || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte | 0x20)
    }

    private static func digit(_ byte: UInt8, isHex: Bool) -> UInt32? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return UInt32(byte - UInt8(ascii: "0"))
        case UInt8(ascii: "a")...UInt8(ascii: "f") where isHex: return UInt32(byte - UInt8(ascii: "a")) + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F") where isHex: return UInt32(byte - UInt8(ascii: "A")) + 10
        default: return nil
        }
    }
}
