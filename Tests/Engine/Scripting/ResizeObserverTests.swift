import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ResizeObserverTests {
    private static let body: String = "<div id=\"a\" style=\"width: 100px; height: 50px; padding: 5px 7px; border: 2px solid\"><div id=\"b\" style=\"height: 10px\">x</div></div><span id=\"s\">text</span>"
    private static let observe: String = "var o = new ResizeObserver(function (list) { list.forEach(function (e) { log.push(e.target.id + ':' + e.contentRect.width + 'x' + e.contentRect.height); }); });"

    // MARK: - Sizes

    @Test func theFirstSizeAndEveryChangeAreReported() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("a:100x50", after: Self.observe + "o.observe(id('a'));")
            await page.expectLog("a:120x60", after: "id('a').style.width = '120px'; id('a').style.height = '60px';")
            await page.expectLog("", after: "id('a').style.color = 'red'; id('a').style.borderWidth = '4px';")
            await page.expectLog("a:0x0", after: "id('a').style.display = 'none';")
            await page.expectLog("a:120x60", after: "id('a').style.display = 'block';")
            await page.expectLog("a:0x0", after: "id('a').remove();")
        }
    }

    @Test func anEntryHasAllBoxes() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("true,true,true,true,7,5,100,50,118,64,true,true,true", after: """
                new ResizeObserver(function (list, observer) { var e = list[0], r = e.contentRect;
                  log.push([this === observer, e instanceof ResizeObserverEntry, e.target === id('a'), r instanceof DOMRectReadOnly, r.x, r.y, e.contentBoxSize[0].inlineSize, e.contentBoxSize[0].blockSize, e.borderBoxSize[0].inlineSize, e.borderBoxSize[0].blockSize,
                    e.devicePixelContentBoxSize[0].inlineSize === Math.round(100 * devicePixelRatio), e.borderBoxSize[0] instanceof ResizeObserverSize, Object.isFrozen(e.borderBoxSize)].join()); }).observe(id('a'));
            """)
        }
    }

    @Test func theBoxDecidesWhatIsWatched() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("a:100x50", after: Self.observe + "o.observe(id('a')); o.observe(id('a'), { box: 'border-box' });")
            await page.expectLog("a:100x50", after: "id('a').style.paddingLeft = '20px';")
        }
    }

    @Test func anInlineElementHasNoContentSize() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("s:0x0", after: Self.observe + "o.observe(id('s'));")
        }
    }

    // MARK: - Order

    @Test func aChangeInTheCallbackIsShownInTheSameFrameOnlyDeeper() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("a100 b100 b110 ResizeObserver loop completed with undelivered notifications. a110", after: """
                addEventListener('error', function (e) { log.push(e.message); });
                var o = new ResizeObserver(function (list) { list.forEach(function (e) { log.push(e.target.id + e.contentRect.width); if (e.target.id === 'a' && e.contentRect.width === 100) id('a').style.width = '110px'; }); });
                o.observe(id('a')); o.observe(id('b'));
            """)
        }
    }

    @Test func anErrorStopsNoOtherObserver() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("second", after: "new ResizeObserver(function () { throw new Error('x'); }).observe(id('a')); new ResizeObserver(function () { log.push('second'); }).observe(id('a'));")
        }
    }

    // MARK: - Stopping and refusing

    @Test func observingCanBeStopped() async throws {
        try await ObservedPage.open(Self.body) { page in
            await page.expectLog("b:100x10", after: Self.observe + "o.observe(id('a')); o.observe(id('b')); o.unobserve(id('a')); o.unobserve(document.body);")
            await page.expectLog("", after: "o.disconnect(); id('b').style.height = '20px';")
        }
    }

    @Test(arguments: [
        "new ResizeObserver()", "new ResizeObserver({})", "ResizeObserver(function () {})", "new ResizeObserver(function () {}).observe()", "new ResizeObserver(function () {}).observe({})", "new ResizeObserver(function () {}).observe(document)",
        "new ResizeObserver(function () {}).observe(document.body, { box: 'x' })", "new ResizeObserverEntry()", "new ResizeObserverSize()", "ResizeObserver.prototype.observe.call({}, document.body)",
    ])
    func wrongUseIsATypeError(code: String) async throws {
        try await ObservedPage.open(Self.body) { page in
            #expect(page.value("nameOf(function () { \(code); })") == "TypeError")
        }
    }
}
