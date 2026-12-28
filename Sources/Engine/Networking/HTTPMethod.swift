// MARK: - HTTPMethod

enum HTTPMethod {
    private static let normalizedNames: Set<String> = ["DELETE", "GET", "HEAD", "OPTIONS", "POST", "PUT"]
    private static let forbiddenNames: Set<String> = ["CONNECT", "TRACE", "TRACK"]

    // Fetch §2.2.1 "normalize": only these six names change to uppercase, so "patch" stays as written.
    static func normalized(_ name: String) -> String {
        let upper: String = name.uppercased()
        return normalizedNames.contains(upper) ? upper : name
    }

    static func isForbidden(_ name: String) -> Bool {
        return forbiddenNames.contains(name.uppercased())
    }

    static func isSafelisted(_ name: String) -> Bool {
        return name == "GET" || name == "HEAD" || name == "POST"
    }

    // RFC 9110 §9.2.1
    static func isSafe(_ name: String) -> Bool {
        return name == "GET" || name == "HEAD" || name == "OPTIONS" || name == "TRACE"
    }

    // RFC 9110 §5.6.2: the characters of a token.
    static func isToken(_ text: String) -> Bool {
        return !text.isEmpty && text.utf8.allSatisfy({ (byte: UInt8) -> Bool in
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"): return true
            default: return tokenMarks.contains(byte)
            }
        })
    }

    private static let tokenMarks: Set<UInt8> = Set("!#$%&'*+-.^_`|~".utf8)
}
