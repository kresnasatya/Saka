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
        if let source: PageSource = outgoing.modes.pageSource, let page = await source(self) {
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
            let inner: RequestContent = RequestContent(method: "GET", headers: HTTPHeaders(), body: nil, modes: outgoing.modes)
            let content: String = try await innerURL.request(content: inner, bypassingCache: bypassingCache).content
            let highlighted: String = await MainActor.run {
                HTMLSyntaxHighlighter(body: content).highlight()
            }
            return (url: self, status: 200, headers: [:], body: Data(highlighted.utf8))
        }

        let secureURL: WebURL = await HSTSStore.shared.upgrade(self)
        if secureURL !== self {
            return try await secureURL.load(referrer: referrer, content: outgoing, bypassingCache: bypassingCache, timer: timer)
        }

        let (answer, redirectedTo, _): Exchanged = try await exchange(outgoing, referrer: referrer, bypassingCache: bypassingCache, timer: timer)
        return (arrival(at: redirectedTo), answer.status, answer.headers, answer.body)
    }

    private typealias Exchanged = (answer: CacheResponse, redirectedTo: String?, addresses: [WebURL])

    // RFC 9111 §4: a stored answer belongs to its own address, so an answer that came after a redirect is not kept.
    private func exchange(_ content: RequestContent, referrer: WebURL?, bypassingCache: Bool, timer: ResourceTimer?) async throws -> Exchanged {
        let key: CacheKey? = content.isCacheable ? CacheKey(self, by: content.modes.initiator, for: content.modes.destination) : nil
        if !bypassingCache, let key: CacheKey, let cached: CacheResponse = await ResponseCache.shared.get(key) {
            timer?.arrived(from: self, (cached.status, cached.headers, cached.body.count), isCached: true)
            return (cached, nil, [self])
        }

        guard let key: CacheKey else { return try await download(content, referrer: referrer, timer: timer) }
        let ticket: RequestOrder.Ticket = await ResponseCache.shared.begin(key)
        do {
            let downloaded: Exchanged = try await download(content, referrer: referrer, timer: timer)
            let now: Date = Date()
            let isKept: Bool = downloaded.redirectedTo == nil && downloaded.answer.status == 200
            let end: Date? = isKept ? CacheLifetime.end(for: downloaded.answer.headers, now: now) : nil
            await ResponseCache.shared.finish(ticket, with: downloaded.answer, until: end, now: now)
            return downloaded
        } catch {
            await ResponseCache.shared.cancel(ticket)
            throw error
        }
    }

    private func download(_ content: RequestContent, referrer: WebURL?, timer: ResourceTimer?) async throws -> Exchanged {
        let request: HTTPRequest = try await makeHTTPRequest(content, referrer: referrer)
        let response: HTTPResponse = try await HTTPExchange.send(request, for: content)
        timer?.arrived(response)
        let answer: CacheResponse = CacheResponse(status: response.status, headers: response.headers.lowercased, body: response.body)
        let visited: [URL] = (response.timing?.redirects ?? []).map(\.url) + [response.url]
        let redirectedTo: String? = response.url == request.url ? nil : response.url.absoluteString
        return (answer, redirectedTo, [self] + visited.map({ WebURL($0.absoluteString) }))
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
            "Accept": content.modes.destination.accept,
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

        FetchMetadata.set(on: &headers, for: content.modes, to: self)

        if let body: Data = content.body {
            headers["Content-Length"] = "\(body.count)"
        }

        return HTTPRequest(method: content.method, url: foundationURL, headers: headers, body: content.body)
    }

    func requestRawBytes(
        _ content: RequestContent, referrer: WebURL? = nil, timer: ResourceTimer? = nil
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
            guard let decoded: DataURL = DataURL(self) else { throw URLError(.cannotDecodeContentData) }
            return (status: 200, headers: ["content-type": decoded.type], data: decoded.body, addresses: [self])
        }

        let secureURL: WebURL = await HSTSStore.shared.upgrade(self)
        if secureURL !== self {
            return try await secureURL.requestRawBytes(content, referrer: referrer, timer: timer)
        }

        let (answer, _, addresses): Exchanged = try await exchange(content, referrer: referrer, bypassingCache: false, timer: timer)
        return (answer.status, answer.headers, answer.body, addresses)
    }

    // Fetch §4.3 "scheme fetch"
    private func blob(for method: String) throws -> BlobURLEntry {
        guard method == "GET", let blobEntry: BlobURLEntry else { throw URLError(.resourceUnavailable) }
        return blobEntry
    }

    func requestSync(_ content: RequestContent, timer: ResourceTimer? = nil) -> (url: WebURL, status: Int, headers: [String: String], content: String)? {
        return BlockingCall.run({ try await self.request(content: content, timer: timer) })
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
