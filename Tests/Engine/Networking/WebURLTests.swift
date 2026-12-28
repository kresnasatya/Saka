import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct WebURLTests {
    // MARK: - init (parsing)
    @Test func parsesHTTPSScheme() {
        let url = WebURL("https://example.com/path")
        #expect(url.scheme == "https")
    }

    @Test func parsesHTTPScheme() {
        let url = WebURL("http://example.com/")
        #expect(url.scheme == "http")
    }

    @Test func parsesHost() {
        let url = WebURL("https://example.com/path")
        #expect(url.host == "example.com")
    }

    @Test func parsesPath() {
        let url = WebURL("https://example.com/some/path")
        #expect(url.path == "/some/path")
    }

    @Test func defaultPortHTTPS() {
        let url = WebURL("https://example.com/")
        #expect(url.port == 443)
    }

    @Test func defaultPortHTTP() {
        let url = WebURL("http://example.com/")
        #expect(url.port == 80)
    }

    @Test func customPort() {
        let url = WebURL("https://example.com:8080/")
        #expect(url.port == 8080)
        #expect(url.host == "example.com")
    }

    @Test func ipv6HostKeepsItsBracketsAndColons() {
        let url: WebURL = WebURL("http://[::1]/a")
        #expect(url.host == "[::1]")
        #expect(url.port == 80)
        #expect(url.toString() == "http://[::1]/a")
    }

    @Test func ipv6HostWithPort() {
        let url: WebURL = WebURL("http://[2001:db8::1]:8080/a")
        #expect(url.host == "[2001:db8::1]")
        #expect(url.port == 8080)
        #expect(url.toString() == "http://[2001:db8::1]:8080/a")
    }

    @Test(arguments: [
        ("https://example.com?q=/a", "example.com", "/?q=/a", nil),
        ("https://example.com#top/a", "example.com", "/", "top/a"),
        ("https://example.com:8080?q", "example.com", "/?q", nil),
        ("https:///example.com/a", "example.com", "/a", nil),
        ("https://?q", "", "/?q", nil),
        ("file:///tmp/a.html", "", "/tmp/a.html", nil),
    ] as [(String, String, String, String?)])
    func theHostEndsWhereThePathQueryOrFragmentStarts(input: String, host: String, path: String, fragment: String?) {
        let url: WebURL = WebURL(input)
        #expect(url.host == host)
        #expect(url.path == path)
        #expect(url.fragment == fragment)
    }

    @Test func missingPathDefaultsToSlash() {
        let url = WebURL("https://example.com")
        #expect(url.path == "/")
    }

    // MARK: - toString

    @Test func toStringOmitsDefaultHTTPSPort() {
        let url = WebURL("https://example.com/path")
        #expect(url.toString() == "https://example.com/path")
    }

    @Test func toStringOmitsDefaultHTTPPort() {
        let url = WebURL("http://example.com/path")
        #expect(url.toString() == "http://example.com/path")
    }

    @Test func toStringIncludesCustomPort() {
        let url = WebURL("http://example.com:8080/path")
        #expect(url.toString() == "http://example.com:8080/path")
    }

    // MARK: - origin

    @Test func origin() {
        let url = WebURL("https://example.com/path")
        #expect(url.origin() == "https://example.com:443")
    }

    // MARK: - resolve

    @Test func resolveAbsoluteURL() {
        let base = WebURL("https://example.com/a/b")
        let resolved = base.resolve("https://other.com/c")
        #expect(resolved.toString() == "https://other.com/c")
    }

    @Test func resolveAbsolutePath() {
        let base = WebURL("https://example.com/a/b")
        let resolved = base.resolve("/c")
        #expect(resolved.toString() == "https://example.com/c")
    }

    @Test func resolveRelativePath() {
        let base = WebURL("https://example.com/a/b")
        let resolved = base.resolve("c")
        #expect(resolved.toString() == "https://example.com/a/c")
    }

    @Test func resolveParentRelativePath() {
        let base = WebURL("https://example.com/a/b/c")
        let resolved = base.resolve("../d")
        #expect(resolved.toString() == "https://example.com/a/d")
    }

    @Test(arguments: [
        ("https://example.com/a/b?old=1", "https://example.com/a/b?new=2#c"), ("https://example.com/", "https://example.com/?new=2#c"),
    ])
    func resolveQueryKeepsThePath(base: String, expected: String) {
        #expect(WebURL(base).resolve("?new=2#c").toString() == expected)
    }

    @Test func resolveProtocolRelative() {
        let base = WebURL("https://example.com/path")
        let resolved = base.resolve("//other.com/page")
        #expect(resolved.toString() == "https://other.com/page")
    }

    @Test func dataURLSplitsMimeTypeFromContent() {
        let url: WebURL = WebURL("data:text/html,<p>hi</p>")
        #expect(url.scheme == "data")
        #expect(url.mimeType == "text/html")
        #expect(url.path == "<p>hi</p>")
    }

    @Test func dataURLWithoutCommaHasNoMimeTypeOrContent() {
        let url: WebURL = WebURL("data:text/html")
        #expect(url.scheme == "data")
        #expect(url.mimeType == "")
        #expect(url.path == "")
    }

    @Test func viewSourceKeepsTheWholeInnerURL() {
        let url: WebURL = WebURL("view-source:https://example.com/a")
        #expect(url.scheme == "view-source")
        #expect(url.path == "https://example.com/a")
    }

    @Test func aboutURLKeepsThePageName() {
        let url: WebURL = WebURL("about:blank")
        #expect(url.scheme == "about")
        #expect(url.path == "blank")
    }

    @Test func aboutURLWithoutPageNameHasEmptyPath() {
        let url: WebURL = WebURL("about:")
        #expect(url.scheme == "about")
        #expect(url.path == "")
    }

    // MARK: - request URL
    @Test func requestKeepsPercentEscapesInPath() async throws {
        let url: WebURL = WebURL("https://example.com/_next/static/chunks/app/%5Blang%5D/page.js")
        let request: HTTPRequest = try await url.makeHTTPRequest(.get, referrer: nil)
        #expect(request.url.absoluteString == "https://example.com/_next/static/chunks/app/%5Blang%5D/page.js")
    }

    @Test func requestWithStrayPercentInPathDoesNotTrap() async throws {
        let url: WebURL = WebURL("https://example.com/100%?q=1")
        let request: HTTPRequest = try await url.makeHTTPRequest(.get, referrer: nil)
        #expect(request.url.absoluteString == "https://example.com/100%25?q=1")
    }

    @Test(arguments: [("a b", "a%20b"), ("a[]=1", "a%5B%5D=1"), ("100%", "100%25"), ("a=%20&b=?/", "a=%20&b=?/")])
    func aQueryWithUnusualCharactersDoesNotTrap(query: String, expected: String) async throws {
        let request: HTTPRequest = try await WebURL("https://example.com/x?\(query)").makeHTTPRequest(.get, referrer: nil)
        #expect(request.url.absoluteString == "https://example.com/x?" + expected)
    }

    @Test(arguments: ["https://a b/", "https://:443/x"])
    func anImpossibleHostIsAnErrorNotACrash(address: String) async {
        await #expect(throws: URLError.self) { try await WebURL(address).makeHTTPRequest(.get, referrer: nil) }
    }

    // Both hosts are IP literals so no HSTS rule set by another suite can
    // upgrade the redirect to https (RFC 6797 §8.1.1 never notes an IP as an HSTS host).
    @Test func redirectToAnotherHostAsksThatHost() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        server.setReply(.canonicalHost("127.0.0.1:\(port)", page: "<p>canonical</p>"))

        let (url, status, _, body): (WebURL, Int, [String: String], String) =
            try await WebURL("http://[::1]:\(port)/page").request(bypassingCache: true)

        #expect(status == 200)
        #expect(body == "<p>canonical</p>")
        #expect(url.toString() == "http://127.0.0.1:\(port)/page")
    }

    @Test func redirectWithoutAFragmentKeepsTheRequestedOne() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        server.setReply(.canonicalHost("127.0.0.1:\(port)", page: "<p id=about>canonical</p>"))

        let response: (url: WebURL, status: Int, headers: [String: String], content: String) =
            try await WebURL("http://[::1]:\(port)/page#about").request(bypassingCache: true)

        #expect(response.url.toString() == "http://127.0.0.1:\(port)/page#about")
    }

    // RFC 9111 §4: an answer is used again only for its own address, and a redirect may lead elsewhere next time.
    @Test func aRedirectIsFollowedAgainNextTime() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        let address: WebURL = WebURL("http://[::1]:\(port)/hop/x")
        server.setReply(.answer(status: 200, headers: ["Cache-Control": "max-age=600"], body: "login"))

        for count: Int in [2, 4] {
            let response: (url: WebURL, status: Int, headers: [String: String], content: String) = try await address.request()
            #expect(server.requests.count == count)
            #expect(response.url.toString() == "http://[::1]:\(port)/landed")
        }
    }
}
