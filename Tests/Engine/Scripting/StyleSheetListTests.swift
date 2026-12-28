import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleSheetListTests {
    private static let css: String = """
        /* first; } */ p, .a>b { color: red; width: 10px !important }
        @media (min-width: 100px) { p { height: 7px } @supports (color: red) { i { color: blue } } }
        @keyframes k { from { opacity: 0 } 50%, to { opacity: 1 } } @font-face { font-family: "x;}"; src: url(a.woff) }
        @layer one, two; @layer one { u { color: red } } @unknown { p { color: red } } .q[title="a{b"] { color: green }
        """

    // MARK: - Reading

    @Test(arguments: [
        ("[document.styleSheets.length, s instanceof CSSStyleSheet, s === document.styleSheets[0], s === own.sheet, s.ownerNode === own, s.href, s.type, s.title, s.disabled, s.parentStyleSheet]", "1,true,true,true,true,,text/css,main,false,"),
        ("Array.from(s.cssRules, function (r) { return r.constructor.name + r.type; })", "CSSStyleRule1,CSSMediaRule4,CSSKeyframesRule7,CSSFontFaceRule5,CSSLayerStatementRule0,CSSLayerBlockRule0,CSSStyleRule1"),
        ("[r[0].selectorText, r[0].style.color, r[0].style.getPropertyPriority('width'), r[0].cssText]", "p, .a > b,red,important,p, .a > b { color: red; width: 10px !important; }"),
        ("[r[1].conditionText, r[1].media.mediaText, r[1].media.length, r[1].cssRules.length, r[1].cssRules[0].parentRule === r[1], r[1].cssRules[0].parentStyleSheet === s, r[1].cssRules[1].conditionText]", "(min-width: 100px),(min-width: 100px),1,2,true,true,(color: red)"),
        ("[r[2].name, r[2].cssRules[1].keyText, r[2].cssRules[1].style.opacity, r[2].cssRules.length]", "k,50%, to,1,2"), ("[r[4].nameList.join('+'), r[5].name, r[6].selectorText]", "one+two,one,.q[title=\"a{b\"]"),
        ("[r[99], r.item(99), r === s.cssRules, r[0] === s.cssRules[0], s.rules === r, String(r), String(document.styleSheets), String(s)]", ",,true,true,true,[object CSSRuleList],[object StyleSheetList],[object CSSStyleSheet]"),
        ("own.textContent = 'u { color: red }'; [own.sheet === s, own.sheet.cssRules.length, s.ownerNode]", "false,1,"), ("own.remove(); [document.styleSheets.length, own.sheet]", "0,"), ("[document.createElement('style').sheet]", ""),
        ("own.media = 'print'; [s.media.mediaText, document.styleSheets.length]", "print,1"),
        ("var h = document.createElement('div'); document.body.append(h); var root = h.attachShadow({ mode: 'open' }); root.innerHTML = '<style>p{}</style>'; [document.styleSheets.length, root.styleSheets.length, root.styleSheets[0].cssRules[0].cssText]", "1,1,p { }"),
    ])
    func sheetsCanBeRead(code: String, expected: String) {
        #expect(Self.evaluate(code) == expected)
    }

    // MARK: - Changing

    @Test(arguments: [
        ("[s.insertRule('#t { width: 33px }', s.cssRules.length), s.cssRules.length]", "7,8", 33), ("s.insertRule('#t { width: 33px }'); s.insertRule('#t { width: 44px }', 1); [r[0].cssText]", "#t { width: 33px; }", 44),
        ("s.insertRule('#t { width: 33px }'); s.deleteRule(0); [r.length]", "7", nil), ("r[1].insertRule('#t { width: 21px }', 0); [r[1].cssRules.length]", "3", 21), ("s.insertRule('#t { width: 1px }'); r[0].style.width = '55px'; [r[0].cssText]", "#t { width: 55px; }", 55),
        ("s.insertRule('.no { width: 12px }'); r[0].selectorText = '#t'; [r[0].selectorText]", "#t", 12), ("s.insertRule('#t { width: 33px }'); s.disabled = true; [s.disabled, r.length]", "true,8", nil), ("s.insertRule('#t { width: 33px }'); s.disabled = true; s.disabled = false; []", "", 33),
        ("s.insertRule('#t { width: 33px }'); own.textContent = ''; []", "", nil), ("s.insertRule('@media (min-width: 1px) { #t { width: 9px } }'); []", "", 9), ("s.insertRule('@media (min-width: 9999px) { #t { width: 9px } }'); r[0].media.mediaText = 'all'; []", "", 9),
    ] as [(String, String, Int?)])
    func aChangedSheetChangesThePage(code: String, expected: String, width: Int?) {
        let page: LayoutTestPage = Self.page()
        #expect(page.frame.js.evaluate("(0, eval)(`\(code)`).join()") == expected)
        #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('t')).width") == width.map({ "\($0)px" }) ?? "774px")
        page.frame.render()
        expectIncrementalMatchesFull(page)
    }

    @Test(arguments: [
        ("s.insertRule('p { } i { }')", "SyntaxError"), ("s.insertRule('')", "SyntaxError"), ("s.insertRule('p {', 0), s.insertRule('nonsense')", "SyntaxError"), ("s.insertRule('p { }', 99)", "IndexSizeError"), ("s.deleteRule(99)", "IndexSizeError"),
        ("new CSSStyleSheet()", "TypeError"), ("s.insertRule()", "TypeError"),
    ])
    func mistakesAreReported(code: String, expected: String) {
        #expect(Self.evaluate("var found = 'none'; try { \(code); } catch (error) { found = error.name; } [found]") == expected)
    }

    @Test func thousandsOfRulesAreAddedQuickly() {
        let page: LayoutTestPage = Self.page()
        let clock: ContinuousClock = ContinuousClock()
        let time: Duration = clock.measure({
            page.frame.js.run(script: "test", code: "for (var i = 0; i < 3000; i++) s.insertRule('.c' + i + ' { width: ' + i + 'px }', s.cssRules.length); document.getElementById('t').className = 'c2999';")
            page.frame.render()
        })
        #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('t')).width") == "2999px")
        #expect(time < .seconds(3))
    }

    // MARK: - Linked sheets

    @Test func onlyRulesOfTheOwnSiteCanBeRead() async throws {
        let html: String = "<html><head><link rel=stylesheet href='/own.css'><link rel=stylesheet href='https://other-sheet.example/other.css'></head><body></body></html>"
        try await ScriptedSite(files: ["/": html, "/own.css": "p { color: red }", "/other.css": "p { width: 5px }"]).open { tab in
            #expect(tab.rootFrame.js.evaluate("""
                var a = document.styleSheets[0], b = document.styleSheets[1], name = 'none'; try { b.cssRules; } catch (error) { name = error.name; }
                [document.styleSheets.length, a.cssRules[0].selectorText, new URL(a.href).pathname, b.href, name, a.ownerNode.tagName].join()
            """) == "2,p,/own.css,https://other-sheet.example/other.css,SecurityError,LINK")
        }
    }

    @Test func scriptsNeverGetTheTextOfAnotherSite() async throws {
        let html: String = "<html><head><link rel=stylesheet href='https://other-sheet.example/other.css'></head><body><div id=t>x</div></body></html>"
        try await ScriptedSite(files: ["/": html, "/other.css": "#t { display: block; width: 5px }"]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            let link: NodeID = try #require(tab.rootFrame.dom.descendants(of: tab.rootFrame.dom.root, tag: "link").first)
            #expect(tab.rootFrame.scriptStylesheet(of: link)?.source == "")
            #expect(tab.rootFrame.scriptStylesheet(of: link)?.isReadable == false)
            js.run(script: "test", code: "document.styleSheets[0].disabled = true;")
            tab.rootFrame.render()
            #expect(js.evaluate("getComputedStyle(document.getElementById('t')).width") != "5px")
            js.run(script: "test", code: "document.styleSheets[0].disabled = false;")
            tab.rootFrame.render()
            #expect(js.evaluate("getComputedStyle(document.getElementById('t')).width") == "5px")
        }
    }

    @Test func aSheetThatWasRedirectedToAnotherSiteStaysSecret() async throws {
        let headers: [String: String] = ["Content-Type": "text/css"]
        let other: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: headers, body: "p { width: 5px }"))
        defer { other.stop() }
        let target: String = try await other.start()
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            server.setReply(.redirect(target))
            tab.rootFrame.js.run(script: "test", code: """
                var link = document.createElement('link'); link.setAttribute('rel', 'stylesheet'); link.setAttribute('href', '/moved.css'); document.body.append(link);
            """)
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("document.styleSheets.length") == 1 }))
            #expect(tab.rootFrame.js.evaluate("var name = 'none'; try { document.styleSheets[0].cssRules; } catch (error) { name = error.name; } name") == "SecurityError")
        }
    }

    // MARK: - Helpers

    private static func page() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><head><style id=own title=main></style></head><body><div id=t>x</div></body></html>", rules: "")
        page.frame.setStyleRules(CSSParser("html, body, div { display: block; }", origin: .userAgent).parse().rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var own = document.getElementById('own'); own.textContent = `\(css)`; document.getElementById('t').style.display = 'block'; var s = document.styleSheets[0], r = s.cssRules;")
        page.frame.render()
        return page
    }

    private static func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = page()
        return withExtendedLifetime(page, { page.frame.js.evaluate("(0, eval)(`\(code)`).join()") })
    }
}
