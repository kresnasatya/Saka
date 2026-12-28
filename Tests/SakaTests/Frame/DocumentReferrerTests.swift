import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentReferrerTests {
    @Test(arguments: IframePage.Child.allCases)
    func anIframeKnowsThePageAroundIt(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            let address: String = page.tab.url.toString()
            #expect(page.outer.evaluate("document.referrer") == "")
            #expect(page.inner.evaluate("document.referrer") == (child == .sameOrigin ? address : page.tab.url.serializedOrigin + "/"))
        }
    }

    @Test func aBlankIframeKnowsItsMaker() async throws {
        try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open { tab in
            tab.rootFrame.js.run(script: "test", code: "var f = document.createElement('iframe'); document.body.append(f);")
            #expect(tab.rootFrame.js.evaluate("f.contentDocument.referrer") == tab.url.toString())
        }
    }

    @Test func aLinkTellsTheNextPage() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<html><body><a href='/referrer-next'>next</a></body></html>"))
        try await ServedPage.open(server, { tab in
            let first: String = tab.url.toString()
            tab.rootFrame.js.run(script: "test", code: "location.href = '/referrer-next'")
            try #require(await ScriptedSite.wait({ server.requests.count == 2 && !tab.isLoading }))
            #expect(server.heads[1].contains("Referer: " + first))
            #expect(tab.rootFrame.js.evaluate("document.referrer") == first)
        })
    }
}
