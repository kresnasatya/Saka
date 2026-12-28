import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BoundingRectTests {
    private static let rules: String = "html { width: 600px; } body, div, p { display: block; } div { height: 40px; width: 200px; } #edge { padding: 5px; border: 3px solid black; }"

    // MARK: - Boxes

    @Test func aBoxHasItsBorderAndItsPlace() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div><div id=edge>b</div>")
        #expect(try Self.numbers("var a = rect('a'), e = rect('edge'); [a.width, a.height, e.width, e.height, e.top - a.top, e.bottom - e.top, e.right - e.left]", in: page) == [200, 40, 216, 56, 40, 56, 216])
        let tree: LayoutTree = page.tree
        let element: ElementRef = try #require(page.firstElement(id: "a"))
        let block: LayoutID = try #require(page.firstBlockID(in: element))
        #expect(try Self.numbers("[rect('a').left, rect('a').top]", in: page) == [Double(tree.x(block)), Double(tree.y(block))])
    }

    @Test(arguments: ["document.createElement('div')", "$('none')", "$('inNone')"])
    func whatIsNotShownHasNoSize(element: String) throws {
        let page: LayoutTestPage = Self.page("<div id=none style='display: none'><p id=inNone>x</p></div>")
        #expect(try Self.numbers("var r = \(element).getBoundingClientRect(); [r.x, r.y, r.width, r.height]", in: page) == [0, 0, 0, 0])
    }

    @Test func textInALineIsMeasuredWithoutItsNeighbours() throws {
        let page: LayoutTestPage = Self.page("<p id=p>before <span id=s>the words</span> after</p>")
        let result: [Double] = try Self.numbers("var s = rect('s'), p = rect('p'); [s.left - p.left, p.right - s.right, s.width, s.height, p.height]", in: page)
        let start: Point = page.textPoint("the", offset: 0)
        #expect(result[0] > 10 && result[1] > 10 && result[2] > 10 && result[3] > 0 && result[3] <= result[4])
        #expect(try abs(Self.numbers("[rect('s').left]", in: page)[0] - Double(start.x)) < 0.01)
    }

    @Test func aRectInAShadowTreeIsMeasured() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div>")
        #expect(try Self.numbers("""
            var root = $('a').attachShadow({ mode: 'closed' }); root.innerHTML = '<b style="display: block; width: 70px; height: 9px"></b>';
            var r = root.firstChild.getBoundingClientRect(); [r.width, r.height, r.top - rect('a').top]
        """, in: page) == [70, 9, 0])
    }

    // MARK: - Every rectangle

    @Test func eachLineOfTextHasItsRect() throws {
        let page: LayoutTestPage = Self.page("<p id=p>before <span id=s>one two<br>three four<br>five</span></p>")
        let result: [Double] = try Self.numbers("""
            var l = $('s').getClientRects(), r = rect('s'); [l.length, l[1].top >= l[0].bottom - 1, l[0].left > l[1].left, Math.min(l[0].left, l[1].left) === r.left, l[0].top === r.top, l[2].bottom === r.bottom, l[1].width > l[2].width].map(Number)
        """, in: page)
        #expect(result == [3, 1, 1, 1, 1, 1, 1])
    }

    @Test func aBoxHasOneRectAndWhatIsHiddenHasNone() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div><div id=none style='display: none'>x</div>")
        #expect(try Self.numbers("""
            var l = $('a').getClientRects(), r = rect('a'), n = $('none').getClientRects();
            [l.length, l[0].width - r.width, l.item(0).top - r.top, l.item(1) === null, l[1] === undefined, l instanceof DOMRectList, l[0] instanceof DOMRect, n.length, document.createElement('p').getClientRects().length, [...l].length].map(Number)
        """, in: page) == [1, 0, 0, 1, 1, 1, 1, 0, 0, 1])
    }

    // MARK: - Up to date

    @Test func aChangeJustMadeCounts() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div><div id=b>b</div>")
        #expect(try Self.numbers("""
            var before = rect('b').top; $('a').style = 'height: 90px'; var moved = rect('b').top - before; $('a').remove(); [moved, rect('b').top - before]
        """, in: page) == [50, -40])
        page.frame.render()
        expectIncrementalMatchesFull(page)
    }

    @Test func askingTwiceDoesNoWork() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div>")
        _ = try Self.numbers("[rect('a').top]", in: page)
        profiler.reset()
        _ = try Self.numbers("[rect('a').top]", in: page)
        #expect(profiler.snapshot()["layout.visited"] == nil)
    }

    @Test func aLayoutInTheBackgroundIsNotWaitedFor() async throws {
        try await ScriptedSite(files: ["/": "<html><body><div id=a style='height: 40px'>a</div></body></html>"]).open { tab in
            let browser: Browser = try #require(tab.browser)
            browser.usesAsyncLayout = true
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "document.getElementById('a').style = 'height: 60px'")
            tab.rootFrame.render()
            #expect(tab.rootFrame.isLayoutInFlight)
            #expect(js.evaluate("document.getElementById('a').getBoundingClientRect().height") == 60)
            #expect(!tab.rootFrame.isLayoutInFlight)
            js.run(script: "test", code: "document.getElementById('a').style = 'height: 80px'")
            #expect(js.evaluate("document.getElementById('a').getBoundingClientRect().height") == 80)
            try? await Task.sleep(nanoseconds: 50_000_000)
            #expect(js.evaluate("document.getElementById('a').getBoundingClientRect().height") == 80)
        }
    }

    @Test func aScriptCanMeasureWhileThePageLoads() async throws {
        let html: String = "<html><head><style>div { width: 123px; height: 30px; }</style></head><body><div id=a>a</div><script>var r = document.getElementById('a').getBoundingClientRect();</script></body></html>"
        try await ScriptedSite(files: ["/": html]).open { tab in
            #expect(tab.rootFrame.js.evaluate("r.width + 'x' + r.height") == "123x30")
        }
    }

    // MARK: - Scrolling and zoom

    @Test func scrollingMovesTheRect() throws {
        let page: LayoutTestPage = Self.page("<div id=a style='height: 3000px'>a</div>")
        let top: Double = try Self.numbers("[rect('a').top]", in: page)[0]
        page.frame.setScroll(150)
        #expect(try Self.numbers("[rect('a').top, scrollY, pageYOffset, scrollX, pageXOffset]", in: page) == [top - 150, 150, 150, 0, 0])
    }

    @Test func scrollingAnElementMovesWhatIsInside() throws {
        let page: LayoutTestPage = Self.page("<div id=box style='overflow: scroll; height: 40px'><p id=p style='height: 500px'>x</p></div>")
        #expect(try Self.numbers("var p = rect('p').top, b = rect('box').top; $('box').scrollTop = 25; [rect('p').top - p, rect('box').top - b]", in: page) == [-25, 0])
    }

    @Test func zoomDoesNotChangeCSSPixels() throws {
        let page: LayoutTestPage = Self.page("<div id=a>a</div>")
        page.tab.zoomBy(true)
        #expect(page.tab.pageZoom > 1)
        #expect(try Self.numbers("[rect('a').width, rect('a').height]", in: page).map({ ($0 * 1000).rounded() / 1000 }) == [200, 40])
        #expect(try Self.numbers("[innerWidth, innerHeight]", in: page) == [(800 / Double(page.tab.pageZoom)).rounded(.down), (600 / Double(page.tab.pageZoom)).rounded(.down)])
    }

    // MARK: - The window

    @Test func aWindowKnowsItsSize() throws {
        let page: LayoutTestPage = Self.page("")
        #expect(try Self.numbers("[innerWidth, innerHeight]", in: page) == [800, 600])
        page.tab.resize(width: 500, height: 300)
        #expect(try Self.numbers("[innerWidth, innerHeight]", in: page) == [500, 300])
    }

    @Test func anIframeKnowsTheSizeItsPageJustGaveIt() async throws {
        try await IframePage.open(.otherOrigin, attributes: "width=300 height=80") { page in
            page.tab.browser?.advanceFrame()
            #expect(page.inner.evaluate("innerWidth + 'x' + innerHeight") == "300x80")
            page.outer.run(script: "test", code: "f.setAttribute('width', 210)")
            #expect(page.inner.evaluate("innerWidth + 'x' + innerHeight") == "210x80")
        }
    }

    // MARK: - Helpers

    private static func page(_ html: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "helpers", code: "function $(id) { return document.getElementById(id); } function rect(id) { return $(id).getBoundingClientRect(); }")
        return page
    }

    private static func numbers(_ code: String, in page: LayoutTestPage) throws -> [Double] {
        let text: String = try #require(page.frame.js.evaluate("(function () { return eval(\(quoted(code))).join(); })()"))
        return try text.split(separator: ",").map({ try #require(Double($0)) })
    }

    private static func quoted(_ code: String) -> String {
        let data: Data? = try? JSONEncoder().encode(code)
        return data.flatMap({ String(data: $0, encoding: .utf8) }) ?? "''"
    }
}
