import Foundation

// MARK: - DataURL

// Fetch §6 "data: URL processor"
struct DataURL {
    let type: String
    let body: Data

    init?(_ url: WebURL) {
        guard url.scheme == "data" else { return nil }
        let bytes: Data = Self.percentDecoded(url.path)
        let declared: String = url.mimeType.trimmingCharacters(in: .whitespaces)
        guard let marker: Range<String.Index> = declared.range(of: ";\\s*base64$", options: [.regularExpression, .caseInsensitive]) else {
            self.type = Self.completed(declared)
            self.body = bytes
            return
        }
        let digits: String = String(decoding: bytes, as: UTF8.self).filter({ !$0.isWhitespace }).trimmingSuffix("=")
        let padding: String = String(repeating: "=", count: (4 - digits.utf8.count % 4) % 4)
        guard digits.utf8.count % 4 != 1, let decoded: Data = Data(base64Encoded: digits + padding) else { return nil }
        self.type = Self.completed(String(declared[..<marker.lowerBound]))
        self.body = decoded
    }

    private static func completed(_ type: String) -> String {
        if type.hasPrefix(";") { return "text/plain" + type }
        return type.contains("/") ? type : "text/plain;charset=US-ASCII"
    }

    // URL Standard §1.3 "percent-decode": a "%" without two hexadecimal digits stays as it is.
    private static func percentDecoded(_ text: String) -> Data {
        let bytes: [UInt8] = Array(text.utf8)
        var decoded: Data = Data(capacity: bytes.count)
        var index: Int = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "%"), index + 2 < bytes.count, let high: UInt8 = hexValue(bytes[index + 1]), let low: UInt8 = hexValue(bytes[index + 2]) {
                decoded.append(high << 4 | low)
                index += 3
            } else {
                decoded.append(bytes[index])
                index += 1
            }
        }
        return decoded
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        return Character(Unicode.Scalar(byte)).hexDigitValue.map({ UInt8($0) })
    }
}

// MARK: - Padding

private extension String {
    func trimmingSuffix(_ mark: Character) -> String {
        return String(self[..<(lastIndex(where: { $0 != mark }).map({ index(after: $0) }) ?? startIndex)])
    }
}
