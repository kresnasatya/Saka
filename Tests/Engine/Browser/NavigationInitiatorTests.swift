import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NavigationInitiatorTests {
    private static let page: String = """
        <body><a id="link" href="/second">x</a><form method="post" action="/second"><input name="q" value="1"><button id="send">x</button></form></body>
        """

    private func initiator(of frame: Frame) -> RequestInitiator? {
        return frame.tab?.history.entry(of: frame.links.id)?.source.initiator
    }

    private func open(_ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": Self.page, "/second": IframePage.inner, "/third": IframePage.inner]).open(check)
    }

    private func arrive(_ tab: BrowserTab, at path: String) async -> Bool {
        return await ScriptedSite.wait({ tab.url.path == path && tab.isLoaded && !tab.isLoading })
    }

    // MARK: - Who starts it

    @Test func theUserStartsWhatIsTyped() async throws {
        try await open { tab in
            #expect(initiator(of: tab.rootFrame) == .user)
            tab.open(TypedAddress(url: tab.url.resolve("/second")))
            #expect(await arrive(tab, at: "/second"))
            #expect(initiator(of: tab.rootFrame) == .user)
        }
    }

    @Test(arguments: [
        "location.href = '/second'", "location.replace('/second')", "document.getElementById('link').click()", "document.getElementById('send').click()",
    ])
    func thePageStartsWhatItLeadsTo(code: String) async throws {
        try await open { tab in
            let site: Site = Site(tab.url)
            tab.rootFrame.js.run(script: "test", code: code)
            #expect(await arrive(tab, at: "/second"))
            #expect(initiator(of: tab.rootFrame) == .page(site))
        }
    }

    @Test func aFrameOfAnotherSiteThatMovesTheWholePageIsTheOneThatStartsIt() async throws {
        try await IframePage.open(.otherOrigin, files: ["/second": IframePage.inner]) { page in
            let top: Site = Site(page.tab.url)
            page.inner.run(script: "test", code: "top.location = '/second'")
            #expect(await arrive(page.tab, at: "/second"))
            #expect(initiator(of: page.tab.rootFrame) == .embedded(in: top))
        }
    }

    // MARK: - Frames

    @Test(arguments: IframePage.Child.allCases)
    func thePageAroundAFrameStartsItsFirstPage(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            #expect(initiator(of: page.child) == .page(Site(page.tab.url)))
        }
    }

    @Test func aFrameIsMovedByThePageThatAsksForIt() async throws {
        try await IframePage.open(.otherOrigin, files: ["/second": IframePage.inner, "/third": IframePage.inner]) { page in
            page.outer.run(script: "test", code: "w.location = 'https://other-site.example/second'")
            #expect(await ScriptedSite.wait({ page.child.url.path == "/second" && !page.tab.isLoading }))
            #expect(initiator(of: page.child) == .page(Site(page.tab.url)))

            page.inner.run(script: "test", code: "location = '/third'")
            #expect(await ScriptedSite.wait({ page.child.url.path == "/third" && !page.tab.isLoading }))
            #expect(initiator(of: page.child) == .embedded(in: Site(page.tab.url)))
        }
    }

    // MARK: - Coming back

    @Test func reloadingAndGoingBackKeepWhoStartedIt() async throws {
        try await open { tab in
            let site: Site = Site(tab.url)
            tab.rootFrame.js.run(script: "test", code: "location.href = '/second'")
            #expect(await arrive(tab, at: "/second"))
            tab.rootFrame.js.run(script: "test", code: "history.pushState(1, '', '/pushed')")
            #expect(initiator(of: tab.rootFrame) == .page(site))

            tab.load(tab.url.resolve("/third"))
            #expect(await arrive(tab, at: "/third"))
            #expect(initiator(of: tab.rootFrame) == .user)

            tab.goBack()
            tab.goBack()
            #expect(await arrive(tab, at: "/second"))
            #expect(initiator(of: tab.rootFrame) == .page(site))

            let old: JSRuntime = tab.rootFrame.js
            tab.reload()
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && !tab.isLoading }))
            #expect(initiator(of: tab.rootFrame) == .page(site))
        }
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.8.3
    @Test func onlyAPageOpeningTheWholeTabIsANavigation() {
        let site: Site = Site(WebURL("https://example.com/"))
        #expect(RequestInitiator.user.openingTopPage == .user)
        #expect(RequestInitiator.page(site).openingTopPage == .navigation(by: site))
        #expect(RequestInitiator.page(nil).openingTopPage == .navigation(by: nil))
        #expect(RequestInitiator.embedded(in: site).openingTopPage == .navigation(by: nil))
    }
}
