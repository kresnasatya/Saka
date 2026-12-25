import Foundation

// MARK: - RequestHeaderRules

enum RequestHeaderRules {
    private static let forbiddenNames: Set<String> = [
        "accept-charset", "accept-encoding", "access-control-request-headers", "access-control-request-method", "connection",
        "content-length", "cookie", "cookie2", "date", "dnt", "expect", "host", "keep-alive", "origin", "referer", "set-cookie",
        "te", "trailer", "transfer-encoding", "upgrade", "via",
    ]
    private static let overridingNames: Set<String> = ["x-http-method", "x-http-method-override", "x-method-override"]
    private static let formTypes: Set<String> = ["application/x-www-form-urlencoded", "multipart/form-data", "text/plain"]
    private static let unsafeMarks: Set<UInt8> = Set("\"():<>?@[\\]{}\u{7F}".utf8)
    private static let languageMarks: Set<UInt8> = Set(" *,-.;=".utf8)

    // Fetch §2.2.2 "header name" and "header value"
    static func isValid(_ name: String, _ value: String) -> Bool {
        return HTTPMethod.isToken(name) && !value.utf8.contains(where: { $0 == 0 || $0 == 0x0A || $0 == 0x0D })
    }

    // Fetch §2.2.2 "forbidden request-header"
    static func isForbidden(_ name: String, _ value: String) -> Bool {
        let name: String = name.lowercased()
        if forbiddenNames.contains(name) || name.hasPrefix("proxy-") || name.hasPrefix("sec-") { return true }
        guard overridingNames.contains(name) else { return false }
        return value.split(separator: ",").contains(where: { (method: Substring) -> Bool in
            HTTPMethod.isForbidden(method.trimmingCharacters(in: .whitespaces))
        })
    }

    // Fetch §2.2.2 "CORS-safelisted request-header"
    static func isSafelisted(_ name: String, _ value: String) -> Bool {
        guard value.utf8.count <= 128 else { return false }
        switch name.lowercased() {
        case "accept":
            return !hasUnsafeByte(value)
        case "accept-language", "content-language":
            return value.utf8.allSatisfy({ (byte: UInt8) -> Bool in
                languageMarks.contains(byte) || (byte < 0x80 && Character(Unicode.Scalar(byte)).isLetter) || (0x30...0x39).contains(byte)
            })
        case "content-type":
            let essence: String = value.prefix(while: { $0 != ";" }).trimmingCharacters(in: .whitespaces).lowercased()
            return !hasUnsafeByte(value) && formTypes.contains(essence)
        default:
            return false
        }
    }

    private static func hasUnsafeByte(_ value: String) -> Bool {
        return value.utf8.contains(where: { ($0 < 0x20 && $0 != 0x09) || unsafeMarks.contains($0) })
    }
}
