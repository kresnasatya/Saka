import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct SizeReadDuringLayoutTests {
    @Test func aQuestionDuringAPassGetsTheAnswerOfAFullLayout() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()

        let height: Double = try Self.height(of: "box", in: page)

        #expect(CGFloat(height) == Self.fullSize(of: "box", in: page)?.height)
        #expect(!page.frame.isLayoutInFlight)
        #expect(page.frame.installedLayoutSize.width == 400)
        #expect(browser.usesAsyncLayout)
    }

    @Test func aChangeDuringThePassCounts() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        page.frame.js.run(script: "test", code: "document.getElementById('box').style = 'height: 90px'")
        #expect(page.frame.isLayoutInFlight)

        #expect(try Self.height(of: "box", in: page) == 90)

        page.tab.browser = nil
        expectIncrementalMatchesFull(page)
        #expect(browser.usesAsyncLayout)
    }

    @Test func anElementAddedDuringThePassHasASize() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        page.frame.js.run(
            script: "test",
            code: "var added = document.createElement('div'); added.id = 'added'; added.style = 'height: 33px'; document.getElementById('box').appendChild(added);"
        )

        #expect(try Self.height(of: "added", in: page) == 33)
        #expect(browser.usesAsyncLayout)
    }

    @Test func boxesThatDidNotChangeAreNotLaidOutAgain() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        page.frame.js.run(script: "test", code: "document.getElementById('box').style = 'height: 90px'")
        profiler.reset()

        #expect(try Self.height(of: "box", in: page) == 90)

        let rebuilt: Int = profiler.snapshot()["layout.rebuilt"]?.count ?? 0
        #expect(rebuilt < Self.paragraphCount, "the work of the pass was thrown away: \(rebuilt) boxes rebuilt")
        #expect(browser.usesAsyncLayout)
    }

    @Test func aQuestionWithoutAChangeLaysOutNothingMore() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        profiler.reset()

        _ = try Self.height(of: "box", in: page)

        #expect(profiler.snapshot()["layout.visited"] == nil)
        #expect(browser.usesAsyncLayout)
    }

    @Test func aPassForAnOldWindowSizeIsNotTheAnswer() throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        page.tab.resize(width: 250, height: 600)

        let width: Double = try Self.number("document.getElementById('box').getBoundingClientRect().width", in: page)

        #expect(CGFloat(width) == Self.fullSize(of: "box", in: page)?.width)
        #expect(page.frame.installedLayoutSize.width == 250)
        #expect(browser.usesAsyncLayout)
    }

    @Test func theLateResultOfAPassIsNotInstalledTwice() async throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        page.frame.js.run(script: "test", code: "document.getElementById('box').style = 'height: 90px'")
        #expect(try Self.height(of: "box", in: page) == 90)

        try await Task.sleep(for: .milliseconds(50))

        #expect(try Self.height(of: "box", in: page) == 90)
        #expect(browser.usesAsyncLayout)
    }

    @Test func aQuestionIsAnsweredWhenEveryPoolThreadIsTaken() throws {
        let busy: DispatchSemaphore = DispatchSemaphore(value: 0)
        let started: DispatchSemaphore = DispatchSemaphore(value: 0)
        let threads: Int = ProcessInfo.processInfo.activeProcessorCount
        for _ in 0..<threads * 2 {
            Task.detached(priority: .userInitiated, operation: {
                started.signal()
                Self.block(on: busy)
            })
        }
        defer { for _ in 0..<threads * 2 { busy.signal() } }
        let limit: DispatchTime = .now() + Self.longestBlock / 2
        for _ in 0..<threads { try #require(started.wait(timeout: limit) == .success, "the pool was not filled") }

        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()
        let asked: Date = Date()
        _ = try Self.height(of: "box", in: page)

        #expect(Date().timeIntervalSince(asked) < Self.longestBlock / 4, "the pass waited for a thread of the pool")
        #expect(browser.usesAsyncLayout)
    }

    @Test func anIframeAsksWhileItsParentIsLaidOut() async throws {
        try await IframePage.open(.sameOrigin, attributes: "style='width: 50%; height: 80px'") { page in
            let browser: Browser = try #require(page.tab.browser)
            browser.advanceFrame()
            page.tab.rootFrame.settleLayout()
            page.child.settleLayout()
            browser.usesAsyncLayout = true
            let before: Double = try Self.width(of: page.inner)
            page.tab.resize(width: 500, height: 600)
            page.tab.rootFrame.render()
            try #require(page.tab.rootFrame.isLayoutInFlight)

            let after: Double = try Self.width(of: page.inner)

            #expect(after < before, "the iframe answered with its old size")
            #expect(!page.tab.rootFrame.isLayoutInFlight)
            #expect(after == Double(page.child.frameWidth))
        }
    }

    // MARK: - Helpers

    private static let paragraphCount: Int = 200
    private nonisolated static let longestBlock: TimeInterval = 20

    private static let html: String = (0..<paragraphCount).map({ "<p>Paragraph \($0) has words that wrap when the viewport is narrow.</p>" }).joined()
        + "<div id=box>box</div>"

    private static func pageDuringAPass() throws -> (LayoutTestPage, Browser) {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "html, body, div, p { display: block; }")
        let browser: Browser = Browser()
        browser.usesAsyncLayout = true
        page.tab.browser = browser
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.tab.resize(width: 400, height: 600)
        page.frame.runAnimationFrame()
        try #require(page.frame.isLayoutInFlight)
        return (page, browser)
    }

    private static func height(of id: String, in page: LayoutTestPage) throws -> Double {
        return try number("document.getElementById('\(id)').getBoundingClientRect().height", in: page)
    }

    private static func number(_ code: String, in page: LayoutTestPage) throws -> Double {
        let value: Double? = page.frame.js.evaluate(code)
        return try #require(value)
    }

    private static func width(of runtime: JSRuntime) throws -> Double {
        let width: Double? = runtime.evaluate("innerWidth")
        return try #require(width)
    }

    private static func fullSize(of id: String, in page: LayoutTestPage) -> Size? {
        let control: LayoutTestPage = LayoutTestPage(html: html, rules: "html, body, div, p { display: block; }")
        control.tab.resize(width: page.frame.frameWidth, height: page.frame.frameHeight)
        control.frame.render()
        return control.firstElement(id: id).flatMap({ control.frame.boundingRect(of: $0.id) }).map({ Size(width: $0.right - $0.left, height: $0.bottom - $0.top) })
    }

    private nonisolated static func block(on semaphore: DispatchSemaphore) {
        _ = semaphore.wait(timeout: .now() + longestBlock)
    }
}
