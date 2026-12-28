import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MissingAPILogTests {
    @Test(arguments: [
        ("typeof WebTransport", "WebTransport"), ("window.WebTransport", "WebTransport"), ("'WebTransport' in window", "WebTransport"),
        ("try { new WebTransport(); } catch (error) {}", "WebTransport"), ("(0, eval)('typeof WebTransport')", "WebTransport"),
        ("document.fonts", "document.fonts"), ("'fonts' in document", "document.fonts"),
        ("document.body.computedStyleMap", "<body>.computedStyleMap"), ("document.createElement('video').canPlayType", "<video>.canPlayType"),
        ("document.body.firstChild.getBoxQuads", "text.getBoxQuads"), ("new Event('x').getModifierState", "event.getModifierState"),
        ("performance.interactionCount", "performance.interactionCount"), ("caches", "caches"), ("document.compatMode", "document.compatMode"),
        ("location.ancestorOrigins", "location.ancestorOrigins"), ("new XMLHttpRequest().upload", "request.upload"),
        ("document.createElement('canvas').getContext('2d').createConicGradient", "canvas.createConicGradient"),
        ("typeof ReadableStream.from", "ReadableStream.from"), ("'from' in window.ReadableStream", "ReadableStream.from"), ("new Blob().textStream", "blob.textStream"), 
        ("Document.prototype.fonts", "document.fonts"), ("new Text().convertPointFromNode", "text.convertPointFromNode"), ("typeof HTMLDocument + typeof RTCPeerConnection", "RTCPeerConnection"),
        ("navigator.serviceWorker", "navigator.serviceWorker"), ("'gpu' in navigator", "navigator.gpu"),
        ("new URL('https://a.example/').username", "url.username"),
        ("screen.orientation", "screen.orientation"), ("'isExtended' in screen", "screen.isExtended"), ("document.createDocumentFragment().moveBefore", "fragment.moveBefore"),
        ("(document.body.shadowRoot || document.body.attachShadow({ mode: 'open' })).adoptedStyleSheets", "shadow.adoptedStyleSheets"), ("document.createElement('video').buffered", "<video>.buffered"),
        ("CSS.registerProperty", "CSS.registerProperty"), ("delete console.debug; console.debug", "console.debug"),
        ("new TypeError().toSource", "JavaScript Error.toSource"), ("Error.prepareIt", "JavaScript Function.prepareIt"), ("'a'.anchorize", "JavaScript String.anchorize"),
        ("[1].contains", "JavaScript Array.contains"), ("Promise.resolve().done", "JavaScript Promise.done"), ("new Uint8Array(1).toText", "JavaScript TypedArray.toText"),
        ("(5).toWords", "JavaScript Number.toWords"), ("(function () {}).delay", "JavaScript Function.delay"),
    ])
    func aMissingFeatureIsNamedOnce(code: String, expected: String) {
        #expect(reports("\(code); \(code)") == [expected])
    }

    @Test(arguments: [
        "window._cf_chl_opt", "typeof jQuery", "document.body.myData", "'myData' in document", "document.body.checked", "document.body[Symbol.iterator]",
        "typeof JSON + typeof WebAssembly + typeof Event", "document.body.innerHTML; document.cookie; window.parent; location.href; new Event('x').type",
        "document.getElementById('x')", "document.body.onclick", "new ReadableStream().getReader().closed; new Blob(['a']).stream().tee(); new URL('https://a.example/').href",
        "URL.revokeObjectURL(URL.createObjectURL(new Blob())); URL.name; new TextDecoder().decode(new TextEncoder().encode('a'))", "ReadableStream.prototype.mine",
        "URL.canParse('x'); new URL('https://a.example/?a').searchParams.get('a'); new URLSearchParams().size",
        "navigator.userAgent; navigator.plugins.length; navigator.javaEnabled(); navigator.webdriver; navigator.oscpu; clientInformation; document.body.tagName",
        "PerformanceObserver.supportedEntryTypes; var o = new PerformanceObserver(function () {}); o.observe({ type: 'mark' }); o.takeRecords(); o.disconnect(); PerformanceObserverEntryList.prototype.mine",
        "new WritableStream().getWriter().ready; new AbortController().signal.aborted; typeof ReadableStream.prototype.pipeTo; AbortSignal.any([])",
        "var l = document.querySelectorAll('body'); l.item(0); l.length; l.forEach(function () {}); l.mine; document.body.children.namedItem('x'); document.body.children.mine",
        "[1, , 3][1]; [1][5]; 'a'[3]; 'a'.at(0); [3, 1].sort().map(String).join(); new Error('x').message; Promise.resolve(1).then(String); new Map([[1, 2]]).get(1); ({}).mine; [1]._mine",
        "screen.width; screen.mine; document.createDocumentFragment().mine; CSS.escape('a'); Storage.prototype.mine; new DOMRect().toJSON",
    ])
    func whatIsNotStandardOrNotMissingIsLeftOut(code: String) {
        #expect(reports(code) == [])
    }

    @Test func aFeatureAPageBringsItselfIsNotMissing() {
        #expect(reports("function WebTransport() {} new WebTransport(); document.body.computedStyleMap = 1; document.body.computedStyleMap") == [])
    }

    @Test func aPageWorksTheSameWhileItIsWatched() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame, missingAPIs: MissingAPILog(output: { _ in }))
        #expect(js.evaluate("""
            var p = document.getElementById('p'), name = 'none', heard = 0;
            try { WebTransport; } catch (error) { name = error.name; }
            p.mine = 5;
            p.addEventListener('x', function () { heard++; });
            p.dispatchEvent(new CustomEvent('x'));
            [name, 'WebTransport' in window, typeof WebTransport, window === globalThis, p instanceof Node, p instanceof EventTarget,
                document instanceof EventTarget, Object.keys(p).join('+'), heard, p.fonts, new Event('x') instanceof Event,
                Object.prototype.toString.call(window), String(location) === location.href].join()
        """) == "ReferenceError,false,undefined,true,true,true,true,mine,1,,true,[object Window],true")
    }

    @Test func aFrameOfTheSameOriginIsWatchedToo() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame, missingAPIs: MissingAPILog(output: { _ in })))
        let iframe: NodeID = page.frame.dom.createElement(tag: "iframe", attributes: [:])
        let child: Frame = Frame(tab: page.tab, parentID: page.frame.links.id, element: iframe, frameWidth: 10, frameHeight: 10)
        child.setURL(WebURL("about:blank"))
        var found: [String] = []
        let js: JSRuntime = JSRuntime(frame: child, missingAPIs: MissingAPILog(output: { found.append($0) }))
        js.run(script: "test", code: "parent.document; typeof WebTransport")
        #expect(found == ["WebTransport"])
    }

    @Test func pagesAreNotWatchedByDefault() {
        #expect(!MissingAPILog.isEnabled)
    }

    private func reports(_ code: String) -> [String] {
        let page: LayoutTestPage = LayoutTestPage(html: "text", rules: "")
        var found: [String] = []
        let js: JSRuntime = JSRuntime(frame: page.frame, missingAPIs: MissingAPILog(output: { found.append($0) }))
        js.run(script: "test", code: code)
        return found
    }
}
