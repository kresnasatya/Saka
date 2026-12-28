import Foundation

// MARK: - WebURL

public class WebURL: @unchecked Sendable {

    private static let dataPrefix: String = "data:"
    private static let viewSourcePrefix: String = "view-source:"
    private static let aboutPrefix: String = "about:"
    private static let blobPrefix: String = "blob:"

    let scheme: String

    var host: String

    let port: Int

    let path: String

    let mimeType: String

    var fragment: String? = nil

    // URL Standard §4.1 "blob URL entry": kept from parsing on, so an address that is revoked
    // later can still be fetched.
    private(set) var blobEntry: BlobURLEntry? = nil

    public init(_ rawURL: String) {
        if rawURL.hasPrefix(Self.dataPrefix) {
            scheme = "data"
            host = ""
            port = 0
            let afterScheme: String = String(rawURL.dropFirst(Self.dataPrefix.count))
            if let commaIdx = afterScheme.firstIndex(of: ",") {
                mimeType = String(afterScheme[afterScheme.startIndex..<commaIdx])
                path = String(afterScheme[afterScheme.index(after: commaIdx)...])
            } else {
                mimeType = ""
                path = ""
            }
            return
        }

        if rawURL.hasPrefix(Self.viewSourcePrefix) {
            scheme = "view-source"
            host = ""
            port = 0
            mimeType = ""
            path = String(rawURL.dropFirst(Self.viewSourcePrefix.count))
            return
        }

        if rawURL.hasPrefix(Self.aboutPrefix) {
            scheme = "about"
            host = ""
            port = 0
            path = String(rawURL.dropFirst(Self.aboutPrefix.count))
            mimeType = ""
            return
        }

        if rawURL.hasPrefix(Self.blobPrefix) {
            scheme = "blob"
            host = ""
            port = 0
            let parts: [Substring] = rawURL.dropFirst(Self.blobPrefix.count).split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            path = String(parts[0])
            mimeType = ""
            fragment = parts.count > 1 ? String(parts[1]) : nil
            blobEntry = BlobURLStore.shared.entry(at: path)
            return
        }

        guard let schemeRange = rawURL.range(of: "://") else {
            scheme = "about"
            host = ""
            port = 0
            path = "blank"
            mimeType = ""
            return
        }

        let parsedScheme: String = String(rawURL[rawURL.startIndex..<schemeRange.lowerBound])
        guard parsedScheme == "http" || parsedScheme == "https" || parsedScheme == "file" else {
            scheme = "about"
            host = ""
            port = 0
            path = "blank"
            mimeType = ""
            return
        }
        scheme = parsedScheme

        // URL Standard §4.4 "special authority ignore slashes state": extra slashes before the host of
        // a web address do not count. A file address has no host, so there they start the path.
        var rest: Substring = rawURL[schemeRange.upperBound...]
        if scheme != "file" {
            rest = rest.drop(while: { $0 == "/" })
        }

        // URL Standard §4.4 "authority state": the host ends at "/", "?" or "#".
        let hostEnd: String.Index = rest.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) ?? rest.endIndex
        var hostPart: String = String(rest[..<hostEnd])
        let pathPart: String = (rest[hostEnd...].hasPrefix("/") ? "" : "/") + rest[hostEnd...]
        if let hashIdx = pathPart.firstIndex(of: "#") {
            path = String(pathPart[pathPart.startIndex..<hashIdx])
            fragment = String(pathPart[pathPart.index(after: hashIdx)...])
        } else {
            path = pathPart
        }

        var defaultPort: Int = scheme == "https" ? 443 : (scheme == "http" ? 80 : 0)
        if hostPart.hasPrefix("["), let close: String.Index = hostPart.firstIndex(of: "]") {
            let afterHost: Substring = hostPart[hostPart.index(after: close)...]
            if afterHost.hasPrefix(":") {
                defaultPort = Int(afterHost.dropFirst()) ?? defaultPort
            }
            hostPart = String(hostPart[...close])
        } else if hostPart.contains(":") {
            let parts: [String.SubSequence] = hostPart.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            hostPart = String(parts[0])
            defaultPort = Int(parts[1]) ?? defaultPort
        }
        host = hostPart
        port = defaultPort
        mimeType = ""
    }

    typealias Loaded = (url: WebURL, status: Int, headers: [String: String], body: Data)

    func request(
        referrer: WebURL? = nil, content outgoing: RequestContent, bypassingCache: Bool = false, timer: ResourceTimer? = nil
    ) async throws -> (
        url: WebURL, status: Int, headers: [String: String], content: String
    ) {
        let loaded: Loaded = try await load(referrer: referrer, content: outgoing, bypassingCache: bypassingCache, timer: timer)
        guard scheme != "blob" else { return (loaded.url, loaded.status, loaded.headers, String(decoding: loaded.body, as: UTF8.self)) }
        let content: String? = String(data: loaded.body, encoding: .utf8)
        if content == nil, scheme == "file" { throw URLError(.cannotDecodeContentData) }
        return (loaded.url, loaded.status, loaded.headers, content ?? "")
    }

    func load(
        referrer: WebURL? = nil, content outgoing: RequestContent, bypassingCache: Bool = false, timer: ResourceTimer? = nil
    ) async throws -> Loaded {
        if let source = BrowserTab.pageSource, let page = await source(scheme, path) {
            timer?.arrived(from: self, (page.status, page.headers, page.content.utf8.count), isCached: false)
            return (url: self, status: page.status, headers: page.headers, body: Data(page.content.utf8))
        }
        if scheme == "about" {
            return (url: self, status: 200, headers: [:], body: Data())
        }

        if scheme == "file" {
            return (url: self, status: 200, headers: [:], body: try Data(contentsOf: URL(fileURLWithPath: path)))
        }

        if scheme == "data" {
            return (url: self, status: 200, headers: [:], body: Data(path.utf8))
        }

        if scheme == "blob" {
            let entry: BlobURLEntry = try blob(for: outgoing.method)
            return (url: self, status: 200, headers: entry.headers, body: entry.data)
        }

        if scheme == "view-source" {
            let innerURL: WebURL = WebURL(path)
            let content: String = try await innerURL.request(content: .get(by: outgoing.modes.initiator), bypassingCache: bypassingCache).content
            let highlighted: String = await MainActor.run {
                HTMLSyntaxHighlighter(body: content).highlight()
            }
            return (url: self, status: 200, headers: [:], body: Data(highlighted.utf8))
        }

        let secureURL: WebURL = await HSTSStore.shared.upgrade(self)
        if secureURL !== self {
            return try await secureURL.load(referrer: referrer, content: outgoing, bypassingCache: bypassingCache, timer: timer)
        }

        let cacheKey: CacheKey = CacheKey(address: toString(), status: outgoing.modes.initiator.status(of: self))
        if outgoing.isCacheable && !bypassingCache {
            if let cached = await ResponseCache.shared.get(cacheKey) {
                timer?.arrived(from: arrival(at: cached.redirectedTo), (cached.status, cached.headers, cached.body.count), isCached: true)
                return (arrival(at: cached.redirectedTo), cached.status, cached.headers, cached.body)
            }
        }

        let request: HTTPRequest = try await makeHTTPRequest(outgoing, referrer: referrer)
        let response: HTTPResponse = try await HTTPExchange.send(request, for: outgoing)
        timer?.arrived(response)
        let redirectedTo: String? = response.url == request.url ? nil : response.url.absoluteString
        let headers: [String: String] = response.headers.lowercased

        if outgoing.isCacheable && response.status == 200 {
            let cacheControl: String = headers["cache-control"] ?? ""
            if cacheControl.contains("no-store") {

            } else if cacheControl.contains("max-age="),
                let range = cacheControl.range(of: "max-age="),
                let maxAge = Int(
                    cacheControl[range.upperBound...].prefix(while: { $0.isNumber })
                )
            {
                await ResponseCache.shared.set(
                    cacheKey,
                    response: CacheResponse(
                        status: response.status,
                        headers: headers,
                        body: response.body,
                        redirectedTo: redirectedTo
                    ),
                    maxAge: maxAge
                )
            } else if cacheControl.isEmpty {
                await ResponseCache.shared.set(
                    cacheKey,
                    response: CacheResponse(
                        status: response.status,
                        headers: headers,
                        body: response.body,
                        redirectedTo: redirectedTo
                    ),
                    maxAge: -1
                )
            }
        }

        return (arrival(at: redirectedTo), response.status, headers, response.body)
    }

    /// Fetch §2.2.6 (location URL) step 4: a redirect target without a fragment
    /// takes the fragment of the request, so `/#about` still scrolls after a
    /// redirect to another host.
    private func arrival(at redirectedTo: String?) -> WebURL {
        guard let redirectedTo: String else { return self }
        let final: WebURL = WebURL(redirectedTo)
        if final.fragment == nil {
            final.fragment = fragment
        }
        return final
    }

    func makeHTTPRequest(_ content: RequestContent, referrer: WebURL?) async throws -> HTTPRequest {
        var components: URLComponents = Foundation.URLComponents()
        components.scheme = scheme
        components.host = host
        components.port =
            (scheme == "https" && port == 443) || (scheme == "http" && port == 80) ? nil : port
        if let questionIdx = path.firstIndex(of: "?") {
            components.percentEncodedPath = PathPercentEncoding.encode(String(path[path.startIndex..<questionIdx]))
            components.percentEncodedQuery = PathPercentEncoding.encode(String(path[path.index(after: questionIdx)...]), allowed: .urlQueryAllowed)
        } else {
            components.percentEncodedPath = PathPercentEncoding.encode(path)
        }

        guard !host.isEmpty, let foundationURL: URL = components.url else { throw URLError(.badURL) }

        var headers: HTTPHeaders = HTTPHeaders([
            "Connection": "keep-alive",
            "User-Agent": UserAgent.value,
            "Accept-Language": PreferredLanguages.header(for: PreferredLanguages.tags),
            "Accept-Encoding": "gzip",
        ])
        for (name, value) in content.headers.values {
            headers[name] = value
        }
        if let referrer: WebURL {
            headers["Referer"] = referrer.toString()
        }
        if content.credentials.allows(self),
            let cookie: String = await CookieJar.shared.header(for: self, method: content.method, by: content.modes.initiator)
        {
            headers["Cookie"] = cookie
        }

        if let body: Data = content.body {
            headers["Content-Length"] = "\(body.count)"
        }

        return HTTPRequest(method: content.method, url: foundationURL, headers: headers, body: content.body)
    }

    func requestRawBytes(
        by initiator: RequestInitiator, referrer: WebURL? = nil, timer: ResourceTimer? = nil
    ) async throws -> (status: Int, headers: [String: String], data: Data, addresses: [WebURL]) {
        if scheme == "file" {
            let data: Data = try Data(contentsOf: URL(fileURLWithPath: path))
            return (status: 200, headers: [:], data: data, addresses: [self])
        }
        if scheme == "about" { return (status: 200, headers: [:], data: Data(), addresses: [self]) }
        if scheme == "blob" {
            let entry: BlobURLEntry = try blob(for: "GET")
            return (status: 200, headers: entry.headers, data: entry.data, addresses: [self])
        }
        if scheme == "data" {
            guard let content: DataURL = DataURL(self) else { throw URLError(.cannotDecodeContentData) }
            return (status: 200, headers: ["content-type": content.type], data: content.body, addresses: [self])
        }

        let secureURL: WebURL = await HSTSStore.shared.upgrade(self)
        if secureURL !== self {
            return try await secureURL.requestRawBytes(by: initiator, referrer: referrer, timer: timer)
        }

        let content: RequestContent = .get(by: initiator)
        let request: HTTPRequest = try await makeHTTPRequest(content, referrer: referrer)
        let response: HTTPResponse = try await HTTPExchange.send(request, for: content)
        timer?.arrived(response)
        let visited: [URL] = (response.timing?.redirects ?? []).map(\.url) + [response.url]
        return (response.status, response.headers.lowercased, response.body, [self] + visited.map({ WebURL($0.absoluteString) }))
    }

    // Fetch §4.3 "scheme fetch"
    private func blob(for method: String) throws -> BlobURLEntry {
        guard method == "GET", let blobEntry: BlobURLEntry else { throw URLError(.resourceUnavailable) }
        return blobEntry
    }

    func requestSync(by initiator: RequestInitiator, timer: ResourceTimer? = nil) -> (url: WebURL, status: Int, headers: [String: String], content: String)? {
        return BlockingCall.run({ try await self.request(content: .get(by: initiator), timer: timer) })
    }

    public func toString() -> String {
        var portPart: String = ":\(port)"
        if scheme == "https" && port == 443 { portPart = "" }
        if scheme == "http" && port == 80 { portPart = "" }
        if scheme == "file" { portPart = "" }
        if scheme == "data" {
            return "data:\(mimeType),\(path)"
        }
        if scheme == "view-source" {
            return "view-source:\(path)"
        }
        if scheme == "about" {
            return "about:\(path)"
        }

        var result: String = scheme == "blob" ? "blob:\(path)" : "\(scheme)://\(host)\(portPart)\(path)"
        if let f = fragment { result += "#\(f)" }
        return result
    }

    var usesDefaultPort: Bool {
        return port == (scheme == "https" ? 443 : (scheme == "http" ? 80 : 0))
    }

    // HTML §7.2.5 "can have its URL rewritten"
    func canBeRewritten(to target: WebURL) -> Bool {
        guard scheme == target.scheme, host == target.host, port == target.port else { return false }
        if scheme == "http" || scheme == "https" { return true }
        if scheme == "file" { return path.prefix(while: { $0 != "?" }) == target.path.prefix(while: { $0 != "?" }) }
        return path == target.path
    }

    func resolve(_ rawURL: String) -> WebURL {
        if rawURL.hasPrefix("#") {
            return WebURL("\(scheme)://\(host):\(port)\(path)\(rawURL)")
        }

        // URL Standard §4.4 "relative state": an input that starts with "?" keeps the base's path.
        if rawURL.hasPrefix("?") {
            return WebURL("\(scheme)://\(host):\(port)\(path.prefix(while: { $0 != "?" }))\(rawURL)")
        }

        if rawURL.contains("://") || rawURL.hasPrefix(Self.blobPrefix) {
            return WebURL(rawURL)
        }

        if rawURL.hasPrefix("//") {
            return WebURL("\(scheme):\(rawURL)")
        }

        if rawURL.hasPrefix("/") {
            return WebURL("\(scheme)://\(host):\(port)\(rawURL)")
        }

        var dir: String
        if let lastSlash = path.lastIndex(of: "/") {
            dir = String(path[path.startIndex..<lastSlash])
        } else {
            dir = ""
        }

        var relURL: String = rawURL
        while relURL.hasPrefix("../") {
            relURL = String(relURL.dropFirst(3))
            if let lastSlash = dir.lastIndex(of: "/") {
                dir = String(dir[dir.startIndex..<lastSlash])
            }
        }

        return WebURL("\(scheme)://\(host):\(port)\(dir)/\(relURL)")
    }

    func origin() -> String {
        return "\(scheme)://\(host):\(port)"
    }

    // HTML §7.1.1 "serialization of an origin": a default port is left out. URL Standard §4.7: a
    // blob address has the origin that its path starts with.
    var serializedOrigin: String {
        if scheme == "blob", path.hasPrefix("http") { return WebURL(path).serializedOrigin }
        guard scheme == "http" || scheme == "https" else { return "null" }
        return usesDefaultPort ? "\(scheme)://\(host)" : "\(scheme)://\(host):\(port)"
    }
}
