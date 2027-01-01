import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DidYouMeanTests {
    private static let intranet: WebURL = WebURL("http://intranet/")

    @Test func searchedWordThatIsAMachineOnTheNetworkOffersIt() async throws {
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (_: String) async -> Bool in true })
        defer { browser.stopAnimationTimer() }

        tab.open(Self.searchForIntranet())

        #expect(await Self.pump({ tab.didYouMean != nil }))
        #expect(tab.didYouMean === Self.intranet)
    }

    @Test func searchedWordThatNoMachineHasOffersNothing() async throws {
        let asked: LookupLog = LookupLog()
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (host: String) async -> Bool in
            await asked.add(host)
            return false
        })
        defer { browser.stopAnimationTimer() }

        tab.open(Self.searchForIntranet())

        #expect(await Self.pump({ await asked.hosts == ["intranet"] }))
        #expect(await !Self.pump({ tab.didYouMean != nil }, seconds: 0.2))
    }

    @Test func answerForAnEarlierNavigationIsIgnored() async throws {
        let gate: LookupGate = LookupGate()
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (_: String) async -> Bool in await gate.wait() })
        defer { browser.stopAnimationTimer() }

        tab.open(Self.searchForIntranet())
        #expect(await Self.pump({ await gate.isWaiting }))
        tab.load(WebURL("about:blank"))
        await gate.open(answer: true)

        #expect(await !Self.pump({ tab.didYouMean != nil }, seconds: 0.2))
    }

    @Test func nextNavigationRemovesTheOffer() async throws {
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (_: String) async -> Bool in true })
        defer { browser.stopAnimationTimer() }
        tab.open(Self.searchForIntranet())
        #expect(await Self.pump({ tab.didYouMean != nil }))

        tab.load(WebURL("about:blank"))

        #expect(tab.didYouMean == nil)
    }

    @Test func dismissedOfferIsGone() async throws {
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (_: String) async -> Bool in true })
        defer { browser.stopAnimationTimer() }
        tab.open(Self.searchForIntranet())
        #expect(await Self.pump({ tab.didYouMean != nil }))

        tab.dismissDidYouMean()

        #expect(tab.didYouMean == nil)
    }

    @Test func addressWithoutAnAlternateNeverLooksUpAHost() async throws {
        let asked: LookupLog = LookupLog()
        let (browser, tab): (Browser, BrowserTab) = try Self.open(lookup: { (host: String) async -> Bool in
            await asked.add(host)
            return true
        })
        defer { browser.stopAnimationTimer() }

        tab.open(TypedAddress(url: WebURL("about:blank")))

        #expect(await !Self.pump({ await !asked.hosts.isEmpty }, seconds: 0.2))
        #expect(tab.didYouMean == nil)
    }

    // MARK: - Helpers

    private static func searchForIntranet() -> TypedAddress {
        TypedAddress(url: WebURL("about:blank"), alternate: intranet)
    }

    private static func open(lookup: @escaping TabServices.HostCheck) throws -> (Browser, BrowserTab) {
        let browser: Browser = Browser()
        browser.services.hostExists = lookup
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        return (browser, try #require(browser.activeTab))
    }

    private static func pump(_ condition: () async -> Bool, seconds: TimeInterval = 10) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(seconds)
        while await !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        return true
    }
}

// MARK: - Lookup doubles

private actor LookupLog {
    private(set) var hosts: [String] = []

    func add(_ host: String) {
        hosts.append(host)
    }
}

private actor LookupGate {
    private var waiter: CheckedContinuation<Bool, Never>? = nil

    var isWaiting: Bool { waiter != nil }

    func wait() async -> Bool {
        await withCheckedContinuation({ (continuation: CheckedContinuation<Bool, Never>) in
            waiter = continuation
        })
    }

    func open(answer: Bool) {
        waiter?.resume(returning: answer)
        waiter = nil
    }
}
