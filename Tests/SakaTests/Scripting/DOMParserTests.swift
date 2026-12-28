import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DOMParserTests {
    // HTML §8.5.1
    @Test(arguments: [
        ("P('<p id=a>x</p>y').documentElement.outerHTML", "<html><head></head><body><p id=\"a\">x</p>y</body></html>"),
        ("P('').documentElement.outerHTML", "<html><head></head><body></body></html>"),
        ("P('<title> a  b </title><body class=c>x').title", "a b"), ("P('<html lang=en><body class=c>x').documentElement.outerHTML", "<html lang=\"en\"><head></head><body class=\"c\">x</body></html>"),
        ("P(5).body.textContent", "5"), ("P('a&amp;b').body.innerHTML", "a&amp;b"), ("P('<svg><path/></svg>').querySelector('path') instanceof SVGElement", "true"),
        ("var d = P('x'); [d instanceof Document, d.nodeType, d.readyState, d.defaultView, d.parentNode]", "true,9,complete,,"),
        ("new DOMParser() instanceof DOMParser && Object.prototype.toString.call(new DOMParser())", "[object DOMParser]"),
    ])
    func markupBecomesADocument(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // HTML §13.2.5.53 to §13.2.5.67
    @Test(arguments: [
        ("<!DOCTYPE html>", "html||"), ("<!doctype HTML>", "html||"), ("<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://a/b.dtd\">", "html|-//W3C//DTD HTML 4.01//EN|http://a/b.dtd"),
        ("<!DOCTYPE html SYSTEM 'about:legacy-compat'>", "html||about:legacy-compat"), ("<!DOCTYPE html public 'a b'>", "html|a b|"), ("<!--c--><!DOCTYPE x>", "x||"), ("", "none"), ("<p>x</p><!DOCTYPE html>", "none"),
    ])
    func theDoctypeIsKept(markup: String, expected: String) {
        #expect(Self.value(of: "var t = P(`\(markup)<p>x</p>`).doctype; t ? [t.name, t.publicId, t.systemId].join('|') : 'none'") == expected)
    }

    @Test(arguments: [
        ("new DOMParser().parseFromString('<a/>', 'text/xml')", "NotSupportedError"), ("new DOMParser().parseFromString('<a/>', 'image/svg+xml')", "NotSupportedError"),
        ("new DOMParser().parseFromString('a', 'text/plain')", "TypeError"), ("new DOMParser().parseFromString('a', 'TEXT/HTML')", "TypeError"), ("new DOMParser().parseFromString('a')", "TypeError"),
        ("DOMParser()", "TypeError"), ("DOMParser.prototype.parseFromString.call({}, 'a', 'text/html')", "TypeError"),
    ])
    func whatIsRefused(code: String, expected: String) {
        #expect(Self.value(of: "var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // MARK: - Nothing in it runs

    // HTML §8.1.3.4 "scripting is disabled"
    @Test(arguments: [
        "P('<script>ran = 1<\\/script>')", "document.body.append(...P('<script>ran = 1<\\/script>').querySelectorAll('script'))", "P('').body.innerHTML = '<script>ran = 1<\\/script>'",
        "var d = P(''), s = d.createElement('script'); s.textContent = 'ran = 1'; d.body.append(s)", "P('<b onclick=\"ran = 1\">x</b>').querySelector('b').dispatchEvent(new Event('click'))",
        "P('<b onclick=\"ran = 1\">x</b>').querySelector('b').click()", "var d = document.implementation.createHTMLDocument(''); d.body.innerHTML = '<b onclick=\"ran = 1\">x</b>'; d.body.firstChild.dispatchEvent(new Event('click'))",
    ])
    func noCodeInItRuns(code: String) {
        #expect(Self.value(of: "ran = 0; \(code); ran") == "0")
    }

    @Test func aScriptMadeForItRunsOnceItIsInThePage() {
        #expect(Self.value(of: "ran = 0; var s = P('').createElement('script'); s.textContent = 'ran = 1'; document.body.append(s); ran") == "1")
        #expect(Self.value(of: "ran = 0; var b = P('<b onclick=\"ran = 1\">x</b>').querySelector('b'); document.body.append(b); b.dispatchEvent(new Event('click')); ran") == "1")
    }

    // HTML §13.2.6.4.7: without scripting, a noscript holds markup.
    @Test(arguments: [
        ("P('<body><noscript><i>x</i></noscript>').querySelector('noscript i').textContent", "x"),
        ("var d = P(''); d.body.innerHTML = '<noscript><i>x</i></noscript>'; d.querySelectorAll('noscript i').length", "1"),
        ("P('<body><noscript>&lt;i&gt;</noscript>').body.innerHTML", "<noscript>&lt;i&gt;</noscript>"), ("var d = P(''); d.body.innerHTML = '<noscript>&lt;i&gt;</noscript>'; d.body.innerHTML", "<noscript>&lt;i&gt;</noscript>"),
        ("P('<head><noscript><style>p {}</style></noscript><title>t</title></head>').head.innerHTML", "<noscript><style>p {}</style></noscript><title>t</title>"),
        ("document.body.innerHTML = '<noscript><i>x</i></noscript>'; document.querySelectorAll('noscript i').length", "0"),
    ])
    func aNoscriptIsMarkupInIt(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - The page is left alone

    @Test func aPageIsNotChangedByIt() async throws {
        try await ScriptedSite(files: ["/": "<title>page</title><p id=\"p\">x</p>"]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var d = new DOMParser().parseFromString('<title>other</title><style>p { width: 7px }</style><iframe id=f src=/x></iframe><img src=/i.png><p id=q>y</p><a href=/other>l</a>', 'text/html');
                d.title = 'changed'; d.body.append('more'); d.querySelector('a').click();
            """)
            tab.rootFrame.settleLayout()
            #expect(js.evaluate("[d.title, document.title, document.querySelectorAll('p, iframe, img, style').length, document.getElementById('q'), typeof q, frames.length, getComputedStyle(p).width === '7px'].join()")
                == "changed,page,1,,undefined,0,false")
            #expect(tab.rootFrame.js === js && !tab.isLoading)
            #expect(tab.allFrames.count == 1)
        }
    }

    @Test func aDeepDocumentIsParsed() {
        #expect(Self.value(of: "var e = P('<div>'.repeat(3000) + 'x').querySelector('div'), n = 0; for (; e; e = e.firstElementChild) n++; n") == "3000")
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setURL(WebURL("https://a.example/"))
            page.frame.setJSRuntime(js)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("function P(markup) { return new DOMParser().parseFromString(markup, 'text/html'); } var ran; String((0, eval)(__code))")
        })
    }
}
