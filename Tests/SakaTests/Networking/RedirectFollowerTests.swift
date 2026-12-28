import Foundation
import Testing

@testable import Engine
@testable import TestSupport

/// The local test server speaks no TLS, and an HSTS header only counts over
/// https (RFC 6797 §8.1), so these tests hand a redirect straight to the
/// follower instead of going through a server. Each test owns its host and
/// forgets its rule at the end.
@Suite struct RedirectFollowerTests {
    @Test func hstsRuleOnARedirectIsRemembered() async throws {
        let host: String = "hsts-redirect.test"

        _ = await Self.follow(
            from: "https://\(host)/", to: "https://www.\(host)/", headers: ["Strict-Transport-Security": "max-age=600"]
        )
        let remembered: Bool = await HSTSStore.shared.isKnown(host)
        await Self.forget(host)

        #expect(remembered)
    }

    @Test func redirectToHTTPOnTheHostThatJustSentHSTSGoesOverHTTPS() async throws {
        let host: String = "hsts-redirect-downgrade.test"

        let next: HTTPRequest = await Self.follow(
            from: "https://\(host)/", to: "http://\(host)/next", headers: ["Strict-Transport-Security": "max-age=600"]
        )
        await Self.forget(host)

        #expect(next.url.absoluteString == "https://\(host)/next")
    }

    @Test func hstsRuleOnAPlainHTTPRedirectIsIgnored() async throws {
        let host: String = "hsts-redirect-plain.test"

        _ = await Self.follow(
            from: "http://\(host)/", to: "http://www.\(host)/", headers: ["Strict-Transport-Security": "max-age=600"]
        )
        let remembered: Bool = await HSTSStore.shared.isKnown(host)
        await Self.forget(host)

        #expect(!remembered)
    }

    @Test func secureCookieFollowsARedirectThatHSTSUpgradedToHTTPS() async throws {
        let host: String = "secure-cookie-hsts.test"

        let next: HTTPRequest = await Self.follow(
            from: "https://\(host)/", to: "http://\(host)/next",
            headers: ["Strict-Transport-Security": "max-age=600", "Set-Cookie": "s=1; Secure"]
        )
        await Self.forget(host)

        #expect(next.headers["Cookie"] == "s=1")
    }

    @Test func secureCookieStaysOffARedirectToPlainHTTP() async throws {
        let host: String = "secure-cookie-plain.test"

        let next: HTTPRequest = await Self.follow(
            from: "https://\(host)/", to: "http://\(host)/next", headers: ["Set-Cookie": "s=1; Secure"]
        )

        #expect(next.url.scheme == "http")
        #expect(next.headers["Cookie"] == nil)
    }

    @Test(arguments: [
        ("s=1; Domain=sso-login.test", "https://login.sso-login.test/", "https://app.sso-login.test/", "s=1"),
        ("s=1", "https://login.sso-host.test/", "https://app.sso-host.test/", nil),
        ("s=1; Domain=sso-away.test", "https://login.sso-away.test/", "https://sso-elsewhere.test/", nil),
    ] as [(String, String, String, String?)])
    func aLoginOnOneSubdomainIsKnownWhereTheRedirectLeads(setCookie: String, source: String, target: String, expected: String?) async throws {
        let next: HTTPRequest = await Self.follow(from: source, to: target, headers: ["Set-Cookie": setCookie])

        #expect(next.headers["Cookie"] == expected)
    }

    private static func follow(from source: String, to target: String, headers: [String: String]) async -> HTTPRequest {
        let next: HTTPRequest = HTTPRequest(method: "GET", url: URL(string: target)!, headers: HTTPHeaders(), body: nil)
        return await RedirectFollower.follow(
            HTTPRedirect(source: URL(string: source)!, headers: HTTPHeaders(headers), next: next)
        )!
    }

    private static func forget(_ host: String) async {
        await HSTSStore.shared.note("max-age=0", from: WebURL("https://\(host)/"))
    }
}
