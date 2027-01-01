import Foundation

// MARK: - ScriptRequest

// Fetch §2.2.5 "request"
struct ScriptRequest: Sendable {
    let url: WebURL
    let page: WebURL
    let referrer: WebURL?
    let content: RequestContent
    let integrity: IntegrityMetadata

    func send(timer: ResourceTimer? = nil) async throws -> ScriptResponse {
        do {
            return try await answer(timer: timer)
        } catch {
            timer?.refused()
            throw error
        }
    }

    // Fetch §4.1 "main fetch"
    private func answer(timer: ResourceTimer?) async throws -> ScriptResponse {
        if url.scheme == "data" { return try readDataURL() }
        let isCrossOrigin: Bool = !isSameOrigin(url)
        if isCrossOrigin { try await prepareForOtherOrigin() }

        let response: WebURL.Loaded = try await url.load(referrer: referrer, content: outgoing(isCrossOrigin: isCrossOrigin), timer: timer)
        if Self.isRefusedRedirect(status: response.status, headers: response.headers) {
            guard content.modes.redirect == .manual else { throw URLError(.redirectToNonExistentLocation) }
            return ScriptResponse(hidden: .opaqueRedirect, url: url)
        }

        let hasLeftOrigin: Bool = isCrossOrigin || !isSameOrigin(response.url)
        if hasLeftOrigin, content.modes.access == .noCORS {
            guard integrity.isEmpty else { throw URLError(.cannotDecodeContentData) }
            return ScriptResponse(hidden: .opaque, url: response.url)
        }

        // Fetch §2.2.2 "forbidden response-header name"
        var headers: [String: String] = response.headers.filter({ $0.key != "set-cookie" && $0.key != "set-cookie2" })
        if hasLeftOrigin {
            guard content.modes.access == .cors, check.allowsReading(response.headers) else {
                print("Cross-origin request to", url.toString(), "not allowed")
                throw URLError(.noPermissionsToReadFile)
            }
            headers = check.visible(headers)
        }
        guard integrity.allows(response.body) else {
            print("The answer of", url.toString(), "does not have the expected hash")
            throw URLError(.cannotDecodeContentData)
        }
        return ScriptResponse(kind: hasLeftOrigin ? .cors : .basic, url: response.url, status: response.status, headers: headers, body: response.body)
    }

    // Fetch §4.3 "scheme fetch"
    private func readDataURL() throws -> ScriptResponse {
        guard let data: DataURL = DataURL(url), integrity.allows(data.body) else { throw URLError(.cannotDecodeContentData) }
        return ScriptResponse(kind: .basic, url: url, status: 200, headers: ["content-type": data.type], body: data.body)
    }

    private func prepareForOtherOrigin() async throws {
        guard url.scheme == "http" || url.scheme == "https" else { throw URLError(.noPermissionsToReadFile) }
        switch content.modes.access {
        case .sameOrigin, .navigate:
            throw URLError(.noPermissionsToReadFile)
        case .noCORS:
            guard HTTPMethod.isSafelisted(content.method) else { throw URLError(.noPermissionsToReadFile) }
        case .cors:
            if content.needsPreflight { try await askPermission() }
        }
    }

    private var check: CORSCheck {
        return CORSCheck(origin: page.serializedOrigin, includesCredentials: content.credentials.isInclude)
    }

    // Fetch §4.3: only the origin of a blob can fetch it. The frame has checked that already.
    private func isSameOrigin(_ address: WebURL) -> Bool {
        return address.blobEntry != nil || address.origin() == page.origin()
    }

    // Fetch §3.2 "`Origin` header": sent to other origins, and to its own for anything but GET and HEAD.
    private func outgoing(isCrossOrigin: Bool) -> RequestContent {
        var outgoing: RequestContent = content
        let isPlain: Bool = content.modes.access == .noCORS
        if isPlain { for name: String in content.unsafeHeaderNames { outgoing.headers[name] = nil } }
        if outgoing.headers["Accept"] == nil { outgoing.headers["Accept"] = "*/*" }
        if (isCrossOrigin && !isPlain) || (content.method != "GET" && content.method != "HEAD") {
            outgoing.headers["Origin"] = page.serializedOrigin
        }
        return outgoing
    }

    // Fetch §4.8 "CORS-preflight fetch"
    private func askPermission() async throws {
        var headers: HTTPHeaders = HTTPHeaders([
            "Accept": "*/*", "Origin": page.serializedOrigin, "Access-Control-Request-Method": content.method,
        ])
        let names: [String] = content.unsafeHeaderNames
        if !names.isEmpty { headers["Access-Control-Request-Headers"] = names.joined(separator: ",") }

        let modes: RequestModes = RequestModes(
            credentials: .omit, initiator: content.modes.initiator, origin: content.modes.origin, destination: content.modes.destination,
            pageSource: content.modes.pageSource
        )
        let question: RequestContent = RequestContent(method: "OPTIONS", headers: headers, body: nil, modes: modes)
        let answer: (url: WebURL, status: Int, headers: [String: String], content: String) =
            try await url.request(referrer: referrer, content: question)
        guard (200..<300).contains(answer.status), check.allowsReading(answer.headers),
            check.allowsSending(content, preflightHeaders: answer.headers)
        else {
            print("Cross-origin", content.method, "to", url.toString(), "not allowed")
            throw URLError(.noPermissionsToReadFile)
        }
    }

    private static func isRefusedRedirect(status: Int, headers: [String: String]) -> Bool {
        return [301, 302, 303, 307, 308].contains(status) && headers["location"] != nil
    }
}
