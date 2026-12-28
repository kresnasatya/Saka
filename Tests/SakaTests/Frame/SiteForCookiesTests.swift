import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SiteForCookiesTests {
    // draft-ietf-httpbis-rfc6265bis-22 §5.2.1
    @Test func aPageAndItsOwnFramesHaveTheSiteOfTheAddressBar() async throws {
        try await IframePage.open(.sameOrigin, files: ["/inner": "<iframe></iframe>"]) { page in
            let site: Site = Site(page.tab.url)
            #expect(page.tab.allFrames.count == 3)
            #expect(page.tab.allFrames.allSatisfy({ $0.siteForCookies == site }))
        }
    }

    @Test func aFrameOfAnotherSiteHasNone() async throws {
        try await IframePage.open(.otherOrigin, files: ["/inner": "<iframe></iframe>"]) { page in
            #expect(page.tab.allFrames.count == 3)
            #expect(page.tab.rootFrame.siteForCookies == Site(page.tab.url))
            #expect(page.tab.allFrames.filter({ $0 !== page.tab.rootFrame }).allSatisfy({ $0.siteForCookies == nil }))
        }
    }

    @Test func aFrameOfTheTopSiteInsideAnotherSiteHasNone() async throws {
        try await IframePage.open(.otherOrigin, files: ["/deep": "<p>x</p>"]) { page in
            let address: String = page.tab.url.resolve("/deep").toString()
            page.inner.run(script: "test", code: "var deep = document.createElement('iframe'); deep.src = '\(address)'; document.body.appendChild(deep);")
            try #require(await ScriptedSite.wait({ page.tab.allFrames.contains(where: { $0.url?.path == "/deep" }) }))

            let deep: Frame = try #require(page.tab.allFrames.first(where: { $0.url?.path == "/deep" }))
            #expect(Site(deep.url) == Site(page.tab.url))
            #expect(deep.siteForCookies == nil)
        }
    }
}
