import Testing

@testable import Engine
@testable import TestSupport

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

    @Test func theDocumentHasTheSameLocation() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL("https://example.com/blog"))
        #expect(JSRuntime(frame: page.frame).evaluate("document.location === location && document.location.pathname === '/blog'") == true)
    }

    @Test func settingTheDocumentLocationOpensThatPage() async throws {
        let page: String = "<html><body><p>x</p></body></html>"
        try await ScriptedSite(files: ["/": page, "/second": page]).open { tab in
            tab.rootFrame.js.run(script: "test", code: "document.location = '/second'")
            #expect(await ScriptedSite.wait({ tab.url.path == "/second" && tab.isLoaded }))
        }
    }

    // MARK: - reload

    @Test func reloadAsksTheServerAgainWithoutAddingABackStep() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<script>window.version = 1</script>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            server.setReply(.page("<script>window.version = 2</script>"))
            tab.rootFrame.js.run(script: "test", code: "location.reload()")
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.version === 2") == true }))
            #expect(!tab.canGoBack)
            #expect(server.requests.count == 2)
        }
    }

    @Test func reloadInAnIframeLeavesTheOuterPageAlone() async throws {
        let site: ScriptedSite = ScriptedSite(files: [
            "/": "<html><body><iframe src=\"/inner\"></iframe></body></html>", "/inner": "<html><body><p>x</p></body></html>",
        ])
        try await site.open { tab in
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && tab.allFrames.allSatisfy({ $0.loaded }) }))
            let inner: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
            let outerRuntime: JSRuntime = tab.rootFrame.js
            let innerRuntime: JSRuntime = inner.js
            innerRuntime.run(script: "test", code: "location.reload()")
            #expect(await ScriptedSite.wait({ inner.js !== innerRuntime && !tab.isLoading }))
            #expect(tab.rootFrame.js === outerRuntime)
            #expect(inner.url?.path == "/inner")
        }
    }
}
