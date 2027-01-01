import Foundation

// MARK: - WorkerRequest

struct WorkerRequest: Sendable {
    let settings: WorkerSettings
    let referrer: WebURL?

    // HTML §8.1.4.2 "fetch a classic worker script": the script has to be of the page's origin, also
    // after a redirect, and one from a server needs a JavaScript type. HTML §7.1.7: a worker from a
    // blob has the policy of the page that made it, any other has the one it came with.
    func load(timer: ResourceTimer? = nil) async throws -> (settings: WorkerSettings, code: String) {
        var content: RequestContent = .get(.worker, by: settings.initiator, from: settings.origin)
        content.modes.pageSource = settings.pageSource
        let response: (url: WebURL, status: Int, headers: [String: String], content: String) =
            try await settings.address.request(referrer: referrer, content: content, timer: timer)
        if response.url.scheme == "blob" { return (settings, response.content) }
        guard (200..<300).contains(response.status), settings.origin.isOrigin(of: response.url),
            MIMEType.isJavaScript(response.headers["content-type"])
        else { throw URLError(.cannotParseResponse) }
        let policy: ContentSecurityPolicyList = ContentSecurityPolicyList(header: response.headers["content-security-policy"], page: response.url)
        let referrerPolicy: ReferrerPolicy = ReferrerPolicy(header: response.headers["referrer-policy"] ?? "")
        let loaded: WorkerSettings = WorkerSettings(
            address: response.url, name: settings.name, origin: settings.origin, policy: policy, referrerPolicy: referrerPolicy, initiator: settings.initiator,
            pageSource: settings.pageSource
        )
        return (loaded, response.content)
    }
}
