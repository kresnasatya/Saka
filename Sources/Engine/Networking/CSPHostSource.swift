import Foundation

// MARK: - CSPHostSource

struct CSPHostSource: Equatable {
    private let scheme: String?
    private let host: String
    private let port: Port
    private let path: String

    private enum Port: Equatable {
        case standard
        case any
        case number(Int)
    }

    // CSP Level 3 §2.3.1, the host-source grammar.
    init?(_ text: String) {
        var rest: Substring = text[...]
        if let separator: Range<String.Index> = text.range(of: "://") {
            let scheme: Substring = text[..<separator.lowerBound]
            guard Self.isScheme(scheme) else { return nil }
            self.scheme = scheme.lowercased()
            rest = text[separator.upperBound...]
        } else {
            self.scheme = nil
        }
        let pathStart: String.Index = rest.firstIndex(of: "/") ?? rest.endIndex
        let path: Substring = rest[pathStart...]
        let authority: [Substring] = rest[..<pathStart].split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard let host: Substring = authority.first, Self.isHost(host), !path.contains(where: { $0 == "?" || $0 == "#" }) else { return nil }
        self.host = host.lowercased()
        self.path = String(path)
        if authority.count == 1 {
            self.port = .standard
        } else if authority[1] == "*" {
            self.port = .any
        } else {
            guard let number: Int = Int(authority[1]), number >= 0 else { return nil }
            self.port = .number(number)
        }
    }

    // CSP Level 3 §6.7.2.8
    func matches(_ url: WebURL, from page: WebURL) -> Bool {
        return !url.host.isEmpty
            && Self.scheme(scheme ?? page.scheme, matches: url.scheme)
            && matchesHost(url.host.lowercased())
            && matchesPort(of: url)
            && matchesPath(url.path)
    }

    // MARK: - Parts

    // CSP Level 3 §6.7.2.9
    static func scheme(_ pattern: String, matches scheme: String) -> Bool {
        return pattern == scheme || (pattern == "http" && scheme == "https")
    }

    // CSP Level 3 §6.7.2.10
    private func matchesHost(_ other: String) -> Bool {
        if host == "*" { return true }
        return host.hasPrefix("*.") ? other.hasSuffix(host.dropFirst()) : other == host
    }

    // CSP Level 3 §6.7.2.11
    private func matchesPort(of url: WebURL) -> Bool {
        switch port {
        case .any: return true
        case .standard: return url.usesDefaultPort
        case .number(let number): return number == url.port
        }
    }

    // CSP Level 3 §6.7.2.12: a path that ends in "/" covers everything below it, any other
    // path has to match completely.
    private func matchesPath(_ urlPath: String) -> Bool {
        if path.isEmpty { return true }
        var pattern: [Substring] = path.split(separator: "/", omittingEmptySubsequences: false)
        let other: [Substring] = urlPath.prefix(while: { $0 != "?" }).split(separator: "/", omittingEmptySubsequences: false)
        if path.hasSuffix("/") {
            guard pattern.count <= other.count else { return false }
            pattern.removeLast()
        } else if pattern.count != other.count {
            return false
        }
        return zip(pattern, other).allSatisfy({ (a: Substring, b: Substring) -> Bool in
            (String(a).removingPercentEncoding ?? String(a)) == (String(b).removingPercentEncoding ?? String(b))
        })
    }

    // MARK: - Grammar

    // RFC 3986 §3.1
    static func isScheme(_ text: Substring) -> Bool {
        guard let first: Character = text.first, first.isASCII, first.isLetter else { return false }
        return text.allSatisfy({ (c: Character) -> Bool in
            c.isASCII && (c.isLetter || c.isNumber || c == "+" || c == "-" || c == ".")
        })
    }

    private static func isHost(_ text: Substring) -> Bool {
        if text == "*" { return true }
        let name: Substring = text.hasPrefix("*.") ? text.dropFirst(2) : text
        return !name.isEmpty && name.allSatisfy({ (c: Character) -> Bool in
            c.isASCII && (c.isLetter || c.isNumber || c == "-" || c == ".")
        })
    }
}
