import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PageLoadTests {
    @Test func cancellingALoadEndsItAtOnceAndDropsItsLateAnswer() async throws {
        try await SlowSite.open(["/": "<p>home</p>", "/slow": "<p>late</p>"]) { (tab: BrowserTab, site: SlowSite) in
            tab.load(site.address("/slow"))
            #expect(await ScriptedSite.wait({ site.wasAsked("/slow") }))
            #expect(tab.isLoading)

            tab.rootFrame.cancelPageLoad()
            #expect(!tab.isLoading)
            site.release()
            try await Task.sleep(nanoseconds: 150_000_000)

            #expect(tab.url.path == "/")
            #expect(!tab.isLoading)
        }
    }

    @Test func aNewLoadEndsTheOldOneAndOnlyTheNewPageShows() async throws {
        try await SlowSite.open(["/": "<p>home</p>", "/slow": "<p>late</p>", "/next": "<p>next</p>"]) { (tab: BrowserTab, site: SlowSite) in
            tab.load(site.address("/slow"))
            #expect(await ScriptedSite.wait({ site.wasAsked("/slow") }))
            tab.load(site.address("/next"))
            site.release()
            #expect(await ScriptedSite.wait({ tab.url.path == "/next" && tab.isLoaded && !tab.isLoading }))
            try await Task.sleep(nanoseconds: 100_000_000)
            #expect(tab.url.path == "/next")
            #expect(!tab.isLoading)
        }
    }
}
