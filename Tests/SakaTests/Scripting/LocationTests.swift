import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct LocationTests {
    private static let parts: String = """
        [
            location.protocol, location.host, location.hostname, location.port,
            location.pathname, location.search, location.hash, location.origin, String(location) === location.href
        ].join(' ')
        """

    @Test(arguments: [
        ("https://example.com:8443/blog/post?q=1#top", "https: example.com:8443 example.com 8443 /blog/post ?q=1 #top https://example.com:8443 true"),
        ("https://example.com/", "https: example.com example.com  /   https://example.com true"),
        ("about:blank", "about:    blank   null true"),
    ])
    func partsOfTheAddress(address: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL(address))
        let js: JSRuntime = JSRuntime(frame: page.frame)
        #expect(js.evaluate(Self.parts) == expected)
    }
}
