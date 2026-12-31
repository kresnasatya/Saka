import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WindowNameTests {
    @Test func aPageCanNameItsWindow() async throws {
        try await open { tab in
            #expect(tab.rootFrame.js.evaluate("var before = window.name; name = 5; [before === '', window.name === '5', typeof name].join()") == "true,true,string")
        }
    }

    // HTML §7.2.2.1: the name belongs to the window, not to the page.
    @Test func theNameStaysForTheNextPageOfTheSite() async throws {
        try await open(files: ["/next": IframePage.inner]) { tab in
            tab.rootFrame.js.run(script: "test", code: "window.name = 'mine'; location.href = '/next'")
            try #require(await ScriptedSite.wait({ tab.url.path == "/next" && !tab.isLoading }))
            #expect(tab.rootFrame.js.evaluate("window.name") == "mine")
        }
    }

    // HTML §7.2.2.1: another site must not read what this one left in the name.
    @Test func anotherSiteDoesNotGetTheName() async throws {
        try await open(files: ["/next": IframePage.inner]) { tab in
            tab.rootFrame.js.run(script: "test", code: "window.name = 'secret'; location.href = 'https://other-site.example/next'")
            try #require(await ScriptedSite.wait({ tab.url.host == "other-site.example" && !tab.isLoading }))
            #expect(tab.rootFrame.js.evaluate("window.name") == "")
        }
    }

    // HTML §7.1.1: every local file has an origin of its own, and a page that is loaded again is still the same page.
    @Test func aLocalFileKeepsTheNameOnlyWhenItIsLoadedAgain() async throws {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("names-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name: String in ["a", "b"] { try "<p>\(name)</p>".write(to: folder.appendingPathComponent("\(name).html"), atomically: true, encoding: .utf8) }
        let browser: Browser = Browser(tracePath: folder.appendingPathComponent("names.trace").path)
        browser.usesAsyncLayout = false
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("file://\(folder.path)/a.html"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        try #require(await ScriptedSite.wait({ tab.isLoaded && !tab.isLoading }))
        let first: JSRuntime = tab.rootFrame.js
        first.run(script: "test", code: "window.name = 'mine'")

        tab.reload()
        try #require(await ScriptedSite.wait({ tab.rootFrame.js !== first && !tab.isLoading }))
        #expect(tab.rootFrame.js.evaluate("window.name") == "mine")

        tab.load(WebURL("file://\(folder.path)/b.html"))
        try #require(await ScriptedSite.wait({ tab.url.path.hasSuffix("/b.html") && !tab.isLoading }))
        #expect(tab.rootFrame.js.evaluate("window.name") == "")
    }

    // HTML §7.2.2.1
    @Test func aReloadThatEndsAtAnotherSiteDoesNotGetTheName() async throws {
        let target: LocalPageServer = try LocalPageServer(reply: .page("<p>other</p>"))
        let source: LocalPageServer = try LocalPageServer(reply: .page("<p>own</p>"))
        defer {
            target.stop()
            source.stop()
        }
        let other: WebURL = WebURL(try await target.start())
        try await ServedPage.open(source) { tab in
            tab.rootFrame.js.run(script: "test", code: "window.name = 'secret'")
            source.setReply(.redirect(other.toString()))
            tab.reload()
            try #require(await ScriptedSite.wait({ tab.url.port == other.port && !tab.isLoading }))
            #expect(tab.rootFrame.js.evaluate("window.name") == "")
        }
    }

    // HTML §4.8.5: the attribute names the window only when that is created.
    @Test(arguments: IframePage.Child.allCases)
    func aFrameStartsWithTheNameOfItsElement(child: IframePage.Child) async throws {
        try await IframePage.open(child, attributes: "name=first") { page in
            #expect(page.inner.evaluate("window.name") == "first")
            page.outer.run(script: "test", code: "f.name = 'second'")
            #expect(page.inner.evaluate("window.name") == "first")
        }
    }

    // HTML §7.2.2.3: a window is found by the name it has now.
    @Test func aFrameThatNamesItselfIsFoundByThatName() async throws {
        try await IframePage.open(.sameOrigin, attributes: "name=first") { page in
            page.inner.run(script: "test", code: "window.name = 'second'")
            #expect(page.outer.evaluate("[f.getAttribute('name'), w.name, window.second === w, frames['second'] === w].join()") == "first,second,true,true")
        }
    }

    // HTML §7.2.2.3: otherwise a frame could put names of its choice on the window around it.
    @Test func aFrameOfAnotherOriginKeepsItsNameToItself() async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.inner.run(script: "test", code: "window.name = 'chosen'")
            #expect(page.outer.evaluate("[nameOf(function () { return w.name; }), typeof window.chosen].join()") == "SecurityError,undefined")
        }
    }

    private func open(files: [String: String] = [:], _ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner].merging(files, uniquingKeysWith: { _, new in new })).open(check)
    }
}
