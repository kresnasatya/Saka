// MARK: - CookiePath

struct CookiePath: Equatable {
    let text: String

    // RFC 6265 §5.2.4: a Path attribute that is empty or does not start with "/" stands for the default path.
    init(attribute: String?, from url: WebURL) {
        if let attribute: String, attribute.hasPrefix("/") {
            self.text = attribute
        } else {
            self.text = Self.defaultPath(of: url)
        }
    }

    // RFC 6265 §5.1.4 "default-path"
    private static func defaultPath(of url: WebURL) -> String {
        let path: Substring = requestPath(of: url)
        guard path.hasPrefix("/"), let end: Substring.Index = path.lastIndex(of: "/"), end != path.startIndex else { return "/" }
        return String(path[..<end])
    }

    // RFC 6265 §5.1.4 step 1: the query is not part of the path.
    private static func requestPath(of url: WebURL) -> Substring {
        return url.path.prefix(while: { $0 != "?" })
    }

    func covers(_ url: WebURL) -> Bool {
        return matches(Self.requestPath(of: url))
    }

    func covers(_ other: CookiePath) -> Bool {
        return matches(other.text[...])
    }

    // RFC 6265 §5.1.4 "path-matches"
    private func matches(_ path: Substring) -> Bool {
        guard path.utf8.starts(with: text.utf8) else { return false }
        let rest: Substring.UTF8View = path.utf8.dropFirst(text.utf8.count)
        return rest.isEmpty || text.hasSuffix("/") || rest.first == UInt8(ascii: "/")
    }
}
