import Foundation

// MARK: - RedirectFollower

enum RedirectFollower {
    // Fetch §4.8: a preflight follows no redirect. A request that needed one would need another for
    // a new origin, and Saka refuses that redirect instead of asking again.
    static func follow(_ redirect: HTTPRedirect, for content: RequestContent = .get) async -> HTTPRequest? {
        await RememberedHeaders.record(redirect.headers, from: redirect.source, credentials: content.credentials)
        if content.isPreflight || content.modes.redirect != .follow { return nil }
        if content.modes.access == .sameOrigin, !isSameOrigin(redirect.source, redirect.next.url) { return nil }
        if content.needsPreflight, !isSameOrigin(redirect.source, redirect.next.url) { return nil }

        var next: HTTPRequest = redirect.next
        let target: WebURL = await HSTSStore.shared.upgrade(WebURL(next.url.absoluteString))
        if target.scheme != next.url.scheme, let upgradedURL: URL = URL(string: target.toString()) {
            next.url = upgradedURL
        }
        let referrerHost: String? = next.headers["Referer"].map({ (referrer: String) -> String in WebURL(referrer).host })
        next.headers["Cookie"] = content.credentials.allows(target)
            ? await CookieJar.shared.header(for: target, method: next.method, referrerHost: referrerHost) : nil
        return next
    }

    private static func isSameOrigin(_ source: URL, _ target: URL) -> Bool {
        return WebURL(source.absoluteString).origin() == WebURL(target.absoluteString).origin()
    }
}
