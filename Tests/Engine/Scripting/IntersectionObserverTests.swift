import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IntersectionObserverTests {
    private static let body: String = """
        <div id="top" style="height: 100px"></div><div id="gap" style="height: 3000px"></div><div id="far" style="height: 200px; width: 100px"></div><div style="height: 3000px"></div>
        """
    private static let boxes: String = """
        <div id="box" style="height: 100px; width: 200px; overflow: scroll; border: 3px solid"><div style="height: 150px"></div><div id="in" style="height: 50px; width: 50px"></div><div style="height: 500px"></div></div><div id="out" style="height: 20px"></div>
        """
    private static let observe: String = "function show(list) { list.forEach(function (e) { log.push(e.target.id + ':' + e.isIntersecting + ':' + Math.round(e.intersectionRatio * 100)); }); }"

    // MARK: - Scrolling

    @Test func enteringAndLeavingTheWindowIsReported() async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(await page.log(after: Self.observe + "var o = new IntersectionObserver(show); o.observe(id('top')); o.observe(id('far'));") == "top:true:100 far:false:0")
            let far: CGFloat = try #require(page.value("id('far').getBoundingClientRect().top").flatMap({ Double($0) }))
            let height: CGFloat = page.tab.rootFrame.frameHeight
            page.run("log = []")
            page.tab.scrollTo(offset: far - height + 50)
            await page.draw()
            #expect(page.value("log.join(' ')") == "top:false:0 far:true:25")
            page.run("log = []")
            page.tab.scrollTo(offset: far - height + 150)
            await page.draw()
            #expect(page.value("log.join(' ')") == "")
            page.tab.scrollTo(offset: 0)
            await page.draw()
            #expect(page.value("log.join(' ')") == "top:true:100 far:false:0")
        }
    }

    @Test func eachThresholdIsReported() async throws {
        try await ObservedPage.open(Self.body) { page in
            _ = await page.log(after: Self.observe + "var o = new IntersectionObserver(show, { threshold: [1, 0.5] }); o.observe(id('far'));")
            let far: CGFloat = try #require(page.value("id('far').getBoundingClientRect().top").flatMap({ Double($0) }))
            for visible: CGFloat in [40, 110, 120, 200, 90] {
                page.tab.scrollTo(offset: far - page.tab.rootFrame.frameHeight + visible)
                await page.draw()
            }
            #expect(page.value("log.slice(1).join(' ')") == "far:true:20 far:true:55 far:true:100 far:true:45")
            #expect(page.value("o.thresholds.join() + Object.isFrozen(o.thresholds)") == "0.5,1true")
        }
    }

    // MARK: - Margins and roots

    @Test func theRootMarginMovesTheEdges() async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(await page.log(after: """
                var o = new IntersectionObserver(function (list) { list.forEach(function (e) { log.push(e.target.id + e.isIntersecting + [e.rootBounds.top, e.rootBounds.left, e.rootBounds.right - innerWidth, e.rootBounds.bottom - 1.5 * innerHeight].join()); }); }, { rootMargin: '-20px 10px 50%' });
                o.observe(id('top')); log.push(o.rootMargin);
            """) == "-20px 10px 50% 10px toptrue20,-10,10,0")
        }
    }

    @Test func aScrollBoxCutsWhatIsInside() async throws {
        try await ObservedPage.open(Self.boxes) { page in
            #expect(await page.log(after: Self.observe + "new IntersectionObserver(show).observe(id('in')); new IntersectionObserver(show, { root: id('box') }).observe(id('in')); new IntersectionObserver(show, { root: id('box') }).observe(id('out')); new IntersectionObserver(show, { root: id('box'), scrollMargin: '60px' }).observe(id('in'));")
                == "in:false:0 in:false:0 out:false:0 in:true:20")
            let box: ElementRef = try #require(treeToList(page.tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == "box" }))
            page.run("log = []")
            page.tab.rootFrame.dom.setScrollOffset(75, of: box.id)
            page.tab.rootFrame.setNeedsPaint()
            await page.draw()
            #expect(page.value("log.join(' ')") == "in:true:50 in:true:50")
        }
    }

    @Test func anEntryHasItsRectangles() async throws {
        try await ObservedPage.open(Self.boxes) { page in
            page.tab.rootFrame.dom.setScrollOffset(75, of: try #require(treeToList(page.tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == "box" })).id)
            #expect(await page.log(after: """
                new IntersectionObserver(function (list, o) { var e = list[0]; function r(x) { return [x.x, x.y, x.width, x.height].join(); }
                  log.push([this === o, e instanceof IntersectionObserverEntry, r(e.boundingClientRect), r(e.intersectionRect), r(e.rootBounds), e.time > 0, e.isVisible, o.root === id('box')].join('|')); }, { root: id('box') }).observe(id('in'));
            """) == "true|true|16,96,50,50|16,96,50,25|16,21,200,100|true|false|true")
        }
    }

    @Test func anElementWithoutABoxDoesNotIntersect() async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(await page.log(after: Self.observe + "id('top').style.display = 'none'; new IntersectionObserver(show).observe(id('top'));") == "top:false:0")
            #expect(await page.log(after: "id('top').style.display = 'block'; id('top').style.height = '0';") == "top:true:100")
        }
    }

    // MARK: - Frames

    @Test func aFrameIsCutByTheWindowAroundIt() async throws {
        let inner: String = "<html><head>\(ObservedPage.style)</head><body><div id=\"x\" style=\"height: 40px\"></div><script>var log = []; new IntersectionObserver(function (list) { list.forEach(function (e) { log.push(e.isIntersecting); }); }).observe(document.getElementById('x'));</script></body></html>"
        try await ObservedPage.open("<div style=\"height: 3000px\"></div><iframe id=\"f\" src=\"/inner\"></iframe><div style=\"height: 3000px\"></div>", files: ["/inner": inner]) { page in
            try #require(await ScriptedSite.wait({ page.tab.allFrames.count >= 2 && !page.tab.isLoading }))
            await page.draw()
            #expect(page.value("id('f').contentWindow.log.join()") == "false")
            page.tab.scrollTo(offset: 2900)
            await page.draw()
            #expect(page.value("id('f').contentWindow.log.join()") == "false,true")
        }
    }

    // MARK: - Stopping and refusing

    @Test func observingCanBeStopped() async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(await page.log(after: Self.observe + "var o = new IntersectionObserver(show); o.observe(id('top')); o.observe(id('top')); o.observe(id('far')); o.unobserve(id('far'));") == "top:true:100")
            #expect(await page.log(after: "o.disconnect(); id('top').remove(); log.push(o.takeRecords().length);") == "0")
        }
    }

    @Test(arguments: [
        ("new IntersectionObserver()", "TypeError"), ("new IntersectionObserver({})", "TypeError"), ("new IntersectionObserver(show, { root: {} })", "TypeError"), ("new IntersectionObserver(show, { rootMargin: '5' })", "SyntaxError"),
        ("new IntersectionObserver(show, { rootMargin: '1px 2px 3px 4px 5px' })", "SyntaxError"), ("new IntersectionObserver(show, { rootMargin: '1em' })", "SyntaxError"), ("new IntersectionObserver(show, { threshold: 1.1 })", "RangeError"),
        ("new IntersectionObserver(show, { threshold: 'x' })", "TypeError"), ("new IntersectionObserver(show).observe({})", "TypeError"), ("new IntersectionObserverEntry()", "TypeError"), ("IntersectionObserver.prototype.observe.call({}, document.body)", "TypeError"),
    ])
    func wrongUseThrows(code: String, expected: String) async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(page.value("function show() {} nameOf(function () { \(code); })") == expected)
        }
    }

    @Test func theOptionsAreShown() async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(page.value("var o = new IntersectionObserver(function () {}, { rootMargin: '', threshold: [], delay: 5, trackVisibility: true, root: document }); [o.rootMargin, o.scrollMargin, o.thresholds, o.delay, o.trackVisibility, o.root === document].join('|')") == "0px 0px 0px 0px|0px 0px 0px 0px|0|100|true|true")
        }
    }
}
