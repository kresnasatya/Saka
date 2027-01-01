import Foundation
import Testing

@testable import Engine

// MARK: - SlowSite

final class SlowSite: @unchecked Sendable {
    private let host: String = "slow-\(UUID().uuidString.lowercased()).example"
    private let pages: [String: String]
    private let lock: NSLock = NSLock()
    private var asked: (paths: Set<String>, isReleased: Bool) = ([], false)

    init(pages: [String: String]) {
        self.pages = pages
    }

    func address(_ path: String) -> WebURL {
        return WebURL("https://\(host)\(path)")
    }

    func wasAsked(_ path: String) -> Bool {
        return lock.withLock({ asked.paths.contains(path) })
    }

    func release() {
        lock.withLock({ asked.isReleased = true })
    }

    @MainActor
    static func open(_ pages: [String: String], _ body: (BrowserTab, SlowSite) async throws -> Void) async throws {
        let site: SlowSite = SlowSite(pages: pages)
        try await PageSourceOverride.with({ (_: String, path: String) in await site.reply(path) }) {
            let browser: Browser = PageSourceOverride.browser(tracePath: NSTemporaryDirectory() + "slow-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: Size(width: 400, height: 300))
            defer {
                site.release()
                browser.stopAnimationTimer()
            }
            browser.newTab(site.address("/"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            try #require(await ScriptedSite.wait({ tab.isLoaded && !tab.isLoading }))
            try await body(tab, site)
        }
    }

    private func reply(_ path: String) async -> (status: Int, headers: [String: String], content: String)? {
        guard let page: String = pages[path] else { return nil }
        lock.withLock({ _ = asked.paths.insert(path) })
        while path.hasPrefix("/slow"), !lock.withLock({ asked.isReleased }), !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        let type: String = path.hasSuffix(".js") ? "text/javascript" : path.hasSuffix(".css") ? "text/css" : "text/html"
        return (200, ["content-type": type], page)
    }
}
