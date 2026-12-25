import Foundation
import Testing

@testable import Engine

// MARK: - IframePage

@MainActor
struct IframePage {
    enum Child: String, CaseIterable, Sendable {
        case sameOrigin = "/inner"
        case otherOrigin = "https://other-site.example/inner"
    }

    static let inner: String = #"<html><head></head><body><p id="inner">inner text</p></body></html>"#

    let tab: BrowserTab
    let child: Frame

    var outer: JSRuntime { tab.rootFrame.js }
    var inner: JSRuntime { child.js }

    static func open(
        _ child: Child, attributes: String = "", files: [String: String] = [:], _ check: (IframePage) async throws -> Void
    ) async throws {
        let html: String = #"<html><body><div id="box"><iframe id="f" \#(attributes) src="\#(child.rawValue)"></iframe></div></body></html>"#
        try await ScriptedSite(files: ["/": html, "/inner": inner].merging(files, uniquingKeysWith: { _, new in new })).open { tab in
            try #require(await ScriptedSite.wait({ tab.allFrames.count >= 2 && !tab.isLoading }))
            await deliverQueuedEvents(in: tab)
            let frame: Frame = try #require(tab.allFrames.first(where: { $0.links.parent == tab.rootFrameID }))
            let page: IframePage = IframePage(tab: tab, child: frame)
            page.outer.run(script: "setUp", code: "var f = document.getElementById('f'), w = f.contentWindow; \(errorName)")
            page.inner.run(script: "setUp", code: errorName)
            try await check(page)
        }
    }

    private static func deliverQueuedEvents(in tab: BrowserTab) async {
        await withCheckedContinuation({ (continuation: CheckedContinuation<Void, Never>) in
            tab.taskRunner.scheduleTask(BrowserTask(name: "queueIsEmpty", priority: .low, { continuation.resume() }))
        })
    }

    static let errorName: String =
        "function nameOf(call) { try { call(); return 'none'; } catch (error) { return error.name; } }"
}
