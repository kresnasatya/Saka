import Foundation

// MARK: - ScriptRequest

struct ScriptRequest: Sendable {
    let url: WebURL
    let page: WebURL
    let referrer: WebURL?
    let content: RequestContent

    func send(timer: ResourceTimer? = nil) async throws -> ScriptResponse {
        let isCrossOrigin: Bool = !isSameOrigin(url)
        if isCrossOrigin {
            guard url.scheme == "http" || url.scheme == "https" else { throw URLError(.noPermissionsToReadFile) }
            if content.needsPreflight { try await askPermission() }
        }

        let response: (url: WebURL, status: Int, headers: [String: String], content: String) =
            try await url.request(referrer: referrer, content: outgoing(isCrossOrigin: isCrossOrigin), timer: timer)
        guard !Self.isRefusedRedirect(status: response.status, headers: response.headers) else {
            timer?.refused()
            throw URLError(.redirectToNonExistentLocation)
        }

        // Fetch §2.2.2 "forbidden response-header name"
        var headers: [String: String] = response.headers.filter({ $0.key != "set-cookie" && $0.key != "set-cookie2" })
        if isCrossOrigin || !isSameOrigin(response.url) {
            guard check.allowsReading(response.headers) else {
                timer?.refused()
                print("Cross-origin request to", url.toString(), "not allowed")
                throw URLError(.noPermissionsToReadFile)
            }
            headers = check.visible(headers)
        }
        return ScriptResponse(url: response.url, status: response.status, headers: headers, body: response.content)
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
        if outgoing.headers["Accept"] == nil { outgoing.headers["Accept"] = "*/*" }
        if isCrossOrigin || (content.method != "GET" && content.method != "HEAD") {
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

        let question: RequestContent = RequestContent(method: "OPTIONS", headers: headers, body: nil, credentials: .omit)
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
