import Foundation

// MARK: - RedirectFollower

enum RedirectFollower {
    @Sendable static func follow(_ redirect: HTTPRedirect) async -> HTTPRequest {
        await RememberedHeaders.record(redirect.headers, from: redirect.source)

        var next: HTTPRequest = redirect.next
        let target: WebURL = await HSTSStore.shared.upgrade(WebURL(next.url.absoluteString))
        if target.scheme != next.url.scheme, let upgradedURL: URL = URL(string: target.toString()) {
            next.url = upgradedURL
        }
        let referrerHost: String? = next.headers["Referer"].map({ (referrer: String) -> String in WebURL(referrer).host })
        next.headers["Cookie"] = await CookieJar.shared.header(for: target, method: next.method, referrerHost: referrerHost)
        return next
    }
}
