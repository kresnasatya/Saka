import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptingGrowthTests {
    @Test func aDeepDocumentIsParsed() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setURL(WebURL("https://a.example/"))
            page.frame.setJSRuntime(js)
            #expect(js.evaluate("""
                var d = new DOMParser().parseFromString('<div>'.repeat(3000) + 'x', 'text/html');
                var e = d.querySelector('div'), n = 0; for (; e; e = e.firstElementChild) n++; String(n)
            """) == "3000")
        })
    }

    @Test func manyRangesAndNodesStayFast() {
        #expect(RangePage.value("""
            var ranges = []; for (var i = 0; i < 50; i++) ranges.push(make(q, 0, q, 1));
            for (var i = 0; i < 2000; i++) box.append(document.createElement('u'));
            var last = make(box, 1000, box, 2000), began = Date.now(); box.innerHTML = ''; [show(last), show(ranges[0]), Date.now() - began < 3000].join()
        """) == "box,0-box,0,box,0-box,0,true")
    }

    @Test func styleChangesDoNotMakeAListLookAgain() {
        let page: LayoutTestPage = LayoutTestPage(html: "<body>\(String(repeating: "<p>x</p>", count: 5000))</body>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        let clock: ContinuousClock = ContinuousClock()
        let time: Duration = clock.measure({
            #expect(js.evaluate("""
                var l = document.getElementsByTagName('p'); for (var i = 0; i < 3000; i++) { l[0].setAttribute('title', i); l.length; }
                l[0].getAttribute('title') + ' ' + l.length
            """) == "2999 5000")
        })
        #expect(time < .seconds(3))
    }
}
