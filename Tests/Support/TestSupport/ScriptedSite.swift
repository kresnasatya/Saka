import Foundation
import Testing

@testable import Engine

// MARK: - ScriptedSite

struct ScriptedSite: Sendable {
    let url: WebURL
    let files: [String: String]
    let pageHeaders: [String: String]

    init(path: String = "/", files: [String: String], pageHeaders: [String: String] = [:]) {
        self.url = WebURL("https://scripted-\(UUID().uuidString.lowercased()).example\(path)")
        self.files = files
        self.pageHeaders = pageHeaders
    }

    @MainActor
    func open(_ body: (BrowserTab) async throws -> Void) async throws {
        try await PageSourceOverride.with({ (_: String, path: String) in self.reply(path) }) {
            let browser: Browser = PageSourceOverride.browser(tracePath: NSTemporaryDirectory() + "scripted-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: Size(width: 800, height: 600))
            defer { browser.stopAnimationTimer() }
            browser.newTab(url)
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            try #require(await Self.wait({ tab.isLoaded }))
            try await body(tab)
            try #require(await Self.wait({ !tab.isLoading }))
        }
    }

    @MainActor
    func openAnotherTab(of tab: BrowserTab) async throws -> BrowserTab {
        let browser: Browser = try #require(tab.browser)
        browser.newTab(url)
        let other: BrowserTab = try #require(browser.activeTab)
        try #require(await Self.wait({ other.isLoaded }))
        return other
    }

    static func wait(
        isolation: isolated (any Actor)? = #isolation, _ condition: () async -> Bool, seconds: TimeInterval = 20
    ) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(seconds)
        while await !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return true
    }

    private func reply(_ path: String) -> (status: Int, headers: [String: String], content: String)? {
        guard let body: String = files[path] else {
            return path.hasPrefix("/missing") ? (404, ["content-type": "text/html"], "") : nil
        }
        if path == url.path {
            return (200, pageHeaders.merging(["content-type": "text/html"], uniquingKeysWith: { old, _ in old }), body)
        }
        let isStyle: Bool = path.hasSuffix(".css")
        return (200, ["content-type": isStyle ? "text/css" : "text/javascript"], body)
    }
}
