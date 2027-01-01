import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PaintJobTests {
    private static let rules: String = "body, div, p { display: block; } #box { overflow: scroll; height: 40px; } #tall { height: 400px; background-color: red; }"
    private static let html: String = "<ol><li>one</li></ol><div id=box><div id=tall>inside</div></div><p id=text>text</p><input id=name value=Ada>"

    @Test func aJobPaintsThePageAsItWasWhenTheJobWasMade() throws {
        let (changed, control): (LayoutTestPage, LayoutTestPage) = (Self.page(), Self.page())
        let job: PaintJob = Self.job(of: changed)

        let box: ElementRef = try #require(changed.firstElement(id: "box"))
        let tall: ElementRef = try #require(changed.firstElement(id: "tall"))
        changed.frame.dom.side.scrollOffsets[box.id] = 30
        changed.frame.dom.set(.number(0.2), for: .opacity, of: tall.id)
        changed.frame.dom.setAttribute("value", "Grace", of: try #require(changed.firstElement(id: "name")).id)
        try #require(changed.firstElement(id: "text")?.children.first?.text).append(" and more")

        #expect(try Self.signature(job.run()) == Self.signature(Self.job(of: control).run()))
    }

    @Test func aJobRunsAwayFromTheMainThread() async throws {
        let (page, control): (LayoutTestPage, LayoutTestPage) = (Self.page(), Self.page())
        let job: JobBox = JobBox(Self.job(of: page))

        let painted: String? = await Task.detached(operation: { job.run() }).value

        #expect(try painted == Self.signature(Self.job(of: control).run()))
    }

    @Test func aSecondJobUsesTheCachesOfTheFirst() throws {
        let page: LayoutTestPage = Self.page()
        let first: PaintedPage = try #require(Self.job(of: page).run())
        profiler.reset()

        let second: PaintedPage? = PaintJob(page.frame.paintPages(), window: .full, revision: 1, caches: first.caches).run()

        #expect(try Self.signature(second) == displaySignature(first.ops))
        let counts: [String: ProfileMetric] = profiler.snapshot()
        #expect((counts["paint.cache.hit.lines"]?.count ?? 0) + (counts["paint.cache.hit.blocks"]?.count ?? 0) > 0)
    }

    @Test func withoutALayoutNothingIsPainted() {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        #expect(PaintJob(tab.rootFrame.paintPages(), window: .full, revision: 0, caches: [:]).run() == nil)
    }

    // MARK: - Helpers

    private static func page() -> LayoutTestPage {
        return LayoutTestPage(html: html, rules: rules)
    }

    private static func job(of page: LayoutTestPage) -> PaintJob {
        return PaintJob(page.frame.paintPages(), window: .full, revision: 0, caches: [:])
    }

    private static func signature(_ painted: PaintedPage?) throws -> String {
        return displaySignature(try #require(painted).ops)
    }
}

// MARK: - JobBox

private final class JobBox: @unchecked Sendable {
    private let job: PaintJob

    init(_ job: PaintJob) {
        self.job = job
    }

    func run() -> String? { job.run().map({ displaySignature($0.ops) }) }
}
