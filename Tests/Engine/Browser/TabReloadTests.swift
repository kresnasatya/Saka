import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabReloadTests {

    @Test func reloadShowsTheLatestVersionOfAFilePage() async throws {
        let path: String = NSTemporaryDirectory() + "reload-\(UUID().uuidString).html"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try "<p>first version</p>".write(toFile: path, atomically: true, encoding: .utf8)
        let (browser, tab): (Browser, BrowserTab) = try Self.open("file://" + path)
        defer { browser.stopAnimationTimer() }
        #expect(await Self.pump({ Self.pageText(tab).contains("first version") }))

        try "<p>second version</p>".write(toFile: path, atomically: true, encoding: .utf8)
        tab.reload()

        #expect(await Self.pump({ Self.pageText(tab).contains("second version") }))
        #expect(browser.activeTab === tab)
    }

    @Test func reloadAsksTheServerAgainInsteadOfShowingTheCachedCopy() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>first version</p>"))
        defer { server.stop() }
        let (browser, tab): (Browser, BrowserTab) = try Self.open(try await server.start())
        defer { browser.stopAnimationTimer() }
        #expect(await Self.pump({ Self.pageText(tab).contains("first version") }))

        server.setReply(.page("<p>second version</p>"))
        tab.reload()

        #expect(await Self.pump({ Self.pageText(tab).contains("second version") }))
        #expect(server.requests.count == 2)
    }

    @Test func reloadingAPageSourceShowsTheLatestSourceInsteadOfTheCachedCopy() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>first version</p>"))
        defer { server.stop() }
        let address: String = try await server.start()
        let (browser, tab): (Browser, BrowserTab) = try Self.open("view-source:" + address)
        defer { browser.stopAnimationTimer() }
        #expect(await Self.pump({ Self.pageText(tab).contains("first version") }))

        server.setReply(.page("<p>second version</p>"))
        tab.reload()

        #expect(await Self.pump({ Self.pageText(tab).contains("second version") }))
    }

    @Test func reloadDoesNotAddABackStep() async throws {
        let path: String = NSTemporaryDirectory() + "reload-\(UUID().uuidString).html"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try "<p>page</p>".write(toFile: path, atomically: true, encoding: .utf8)
        let (browser, tab): (Browser, BrowserTab) = try Self.open("file://" + path)
        defer { browser.stopAnimationTimer() }
        #expect(await Self.pump({ tab.isLoaded }))

        tab.reload()
        tab.reload()

        #expect(!tab.canGoBack)
        #expect(!tab.canGoForward)
    }

    @Test func reloadRetriesAPageThatFailedToLoad() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .hangUp)
        defer { server.stop() }
        let (browser, tab): (Browser, BrowserTab) = try Self.open(try await server.start())
        defer { browser.stopAnimationTimer() }
        #expect(await Self.pump({ !server.requests.isEmpty }))
        #expect(await Self.pump({ !tab.isLoading }))
        #expect(tab.url == nil)

        server.setReply(.page("<p>back online</p>"))
        tab.reload()

        #expect(await Self.pump({ Self.pageText(tab).contains("back online") }))
    }

    @Test func reloadingAFormResultSendsTheFormAgainWhenConfirmed() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>thanks</p>"))
        defer { server.stop() }
        let address: String = try await server.start()
        let prompts: Prompts = Prompts(answer: true)
        let (browser, tab): (Browser, BrowserTab) = try Self.open("about:blank", confirm: prompts.ask)
        defer { browser.stopAnimationTimer() }
        try #require(await Self.pump({ tab.isLoaded }))
        tab.load(WebURL(address), payload: "q=1")
        #expect(await Self.pump({ Self.pageText(tab).contains("thanks") }))

        tab.reload()

        #expect(await Self.pump({ server.requests.count == 2 }))
        #expect(server.requests.last == LocalPageServer.Request(method: "POST", body: "q=1"))
        #expect(prompts.titles == ["Resubmit form?"])
    }

    @Test func reloadingAFormResultSendsNothingWhenDeclined() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>thanks</p>"))
        defer { server.stop() }
        let address: String = try await server.start()
        let (browser, tab): (Browser, BrowserTab) = try Self.open("about:blank", confirm: Prompts(answer: false).ask)
        defer { browser.stopAnimationTimer() }
        try #require(await Self.pump({ tab.isLoaded }))
        tab.load(WebURL(address), payload: "q=1")
        #expect(await Self.pump({ Self.pageText(tab).contains("thanks") }))

        tab.reload()
        tab.load(WebURL(address))

        #expect(await Self.pump({ server.requests.contains(where: { $0.method == "GET" }) }))
        #expect(await Self.pump({ !tab.isLoading }))
        #expect(server.requests.map(\.method) == ["POST", "GET"])
    }

    // MARK: - Helpers

    private static func open(_ address: String, confirm: TabServices.Confirmation? = nil) throws -> (Browser, BrowserTab) {
        let browser: Browser = Browser()
        if let confirm { browser.services.showConfirm = confirm }
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(WebURL(address))
        browser.pauseAnimationTimer()
        return (browser, try #require(browser.activeTab))
    }

    private static func pageText(_ tab: BrowserTab) -> String {
        treeToList(tab.rootFrame.nodes).compactMap({ $0.text }).map(\.text).joined()
    }

    private static func pump(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        return true
    }
}

// MARK: - Prompts

private final class Prompts: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private let answer: Bool
    private var asked: [String] = []

    var titles: [String] { lock.withLock({ asked }) }

    init(answer: Bool) {
        self.answer = answer
    }

    func ask(_ title: String, _: String) -> Bool {
        lock.withLock({ asked.append(title) })
        return answer
    }
}
