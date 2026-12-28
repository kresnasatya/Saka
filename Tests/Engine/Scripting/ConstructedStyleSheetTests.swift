import Testing

@testable import Engine
@testable import TestSupport

// CSSOM §6.1.2 and §6.2.3
@Suite(.serialized)
@MainActor
struct ConstructedStyleSheetTests {
    // MARK: - The sheet

    @Test(arguments: [
        ("[n instanceof CSSStyleSheet, n.cssRules.length, n.ownerNode, n.href, n.title, n.disabled, n.media.mediaText === '', n.type, n.parentStyleSheet, document.styleSheets.length]", "true,0,,,,false,true,text/css,,0"),
        ("n.replaceSync('p { color: red } i { }'); [n.cssRules.length, n.cssRules[0].cssText, n.cssRules[0].parentStyleSheet === n]", "2,p { color: red; },true"),
        ("var l = n.cssRules, r; n.replaceSync('p { }'); r = l[0]; n.replaceSync('a { } b { }'); [l === n.cssRules, l.length, r.parentStyleSheet]", "true,2,"),
        ("n.insertRule('p { }'); n.insertRule('i { }', 1); n.deleteRule(0); [n.cssRules.length, n.cssRules[0].selectorText]", "1,i"), ("n.replaceSync('@import url(a.css); p { }'); n.cssRules.length", "1"),
        ("var k = new CSSStyleSheet({ media: 'print', disabled: true }); [k.media.mediaText, k.disabled]", "print,true"), ("new CSSStyleSheet({ media: k0.media }).media.mediaText", "screen"),
        ("[n.replaceSync(''), typeof n.replace('').then]", ",function"),
    ])
    func aScriptMakesASheet(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test(arguments: [
        ("CSSStyleSheet()", "TypeError"), ("new StyleSheet()", "TypeError"), ("n.replaceSync()", "TypeError"), ("n.insertRule('@import url(a.css)')", "SyntaxError"), ("document.adoptedStyleSheets = [{}]", "TypeError"), ("document.adoptedStyleSheets = 5", "TypeError"),
        ("document.adoptedStyleSheets.push(5)", "TypeError"), ("var s = document.createElement('style'); s.textContent = 'p { }'; document.body.append(s); s.sheet.replaceSync('')", "NotAllowedError"), ("document.adoptedStyleSheets = [document.querySelector('style').sheet]", "TypeError"),
        ("var s = document.createElement('style'); s.textContent = 'p { }'; document.body.append(s); document.adoptedStyleSheets = [s.sheet]", "NotAllowedError"), ("new CSSStyleSheet({ baseURL: 'https://' })", "NotAllowedError"),
    ])
    func mistakesAreReported(code: String, expected: String) {
        #expect(Self.value(of: "var found = 'none'; try { \(code); } catch (error) { found = error.name; } found") == expected)
    }

    @Test func aPromiseTellsWhenTheRulesAreReplaced() async throws {
        try await ScriptedSite(files: ["/": "<body><style>p { }</style></body>"]).open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var n = new CSSStyleSheet(), log = [];
                n.replace('p { } i { }').then(function (sheet) { log.push(sheet === n, sheet.cssRules.length); return document.styleSheets[0].replace(''); }).catch(function (error) { log.push(error.name); });
            """)
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("log.join()") == "true,2,NotAllowedError" }))
        }
    }

    // MARK: - The page

    @Test(arguments: [
        ("n.replaceSync('#t { width: 5px }')", nil), ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]", 5), ("document.adoptedStyleSheets = [n]; n.replaceSync('#t { width: 6px }')", 6), ("document.adoptedStyleSheets.push(n); n.insertRule('#t { width: 7px }')", 7),
        ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets.push(n); document.adoptedStyleSheets.pop()", nil), ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; document.adoptedStyleSheets = []", nil),
        ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; n.disabled = true", nil), ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; n.media.mediaText = 'print'", nil), ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; n.media.mediaText = 'screen'", 5),
        ("n.replaceSync('#t { width: 5px'); k0.replaceSync('#t { height: 1px } #t { width: 8px }'); document.adoptedStyleSheets = [n, k0]", 8), ("n.replaceSync('#t { width: 5px }'); k0.replaceSync('#t { width: 8px }'); document.adoptedStyleSheets = [k0, n]", 5),
        ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; var s = document.createElement('style'); s.textContent = '#t { width: 9px }'; document.body.append(s)", 5),
        ("n.replaceSync('#t { width: 5px }'); document.adoptedStyleSheets = [n]; n.cssRules[0].style.width = '11px'", 11),
    ] as [(String, Int?)])
    func thePageUsesTheSheetsItAdopts(code: String, width: Int?) {
        let found: String? = Self.value(of: "\(code); parseFloat(getComputedStyle(document.getElementById('t')).width)")
        #expect(width == nil ? Double(found ?? "0")! > 100 : found == width.map({ "\($0)" }))
    }

    @Test(arguments: [
        ("[Array.isArray(document.adoptedStyleSheets), document.adoptedStyleSheets === document.adoptedStyleSheets, document.adoptedStyleSheets.length, 'adoptedStyleSheets' in Document.prototype, 'adoptedStyleSheets' in ShadowRoot.prototype]", "true,true,0,true,true"),
        ("var l = document.adoptedStyleSheets; document.adoptedStyleSheets = new Set([n, k0]); [l === document.adoptedStyleSheets, l.length, l[0] === n, l.indexOf(k0), document.styleSheets.length]", "true,2,true,1,0"),
        ("document.adoptedStyleSheets = [n]; try { document.adoptedStyleSheets = [k0, 5]; } catch (error) {} [document.adoptedStyleSheets.length, document.adoptedStyleSheets[0] === n]", "1,true"),
    ])
    func theListIsAnArray(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test func aSheetIsSharedByShadowTreesAndStaysInside() {
        #expect(Self.value(of: """
            n.replaceSync(':host { width: 40px } p { width: 5px }'); var wide = function (e) { return getComputedStyle(e).width; };
            var roots = [1, 2].map(function () { var h = document.createElement('div'), r = h.attachShadow({ mode: 'open' }); r.innerHTML = '<p>x</p>'; r.adoptedStyleSheets = [n]; document.body.append(h); return r; });
            var outside = document.createElement('p'); document.body.append(outside);
            var first = [wide(roots[0].firstChild), wide(roots[1].firstChild), wide(roots[0].host), wide(outside) === '5px'];
            n.replaceSync('p { width: 6px }'); first.concat(wide(roots[0].firstChild), wide(roots[1].firstChild))
        """) == "5px,5px,40px,false,6px,6px")
    }

    @Test func aStyledTreeCanBeShownLater() {
        let page: LayoutTestPage = Self.page()
        page.frame.js.run(script: "test", code: "var h = document.createElement('div'), r = h.attachShadow({ mode: 'open' }); r.innerHTML = '<p>x</p>'; n.replaceSync('p { width: 5px }'); r.adoptedStyleSheets = [n];")
        page.frame.render()
        #expect(page.frame.js.evaluate("document.body.append(h); getComputedStyle(r.firstChild).width") == "5px")
        page.frame.render()
        expectIncrementalMatchesFull(page)
    }

    @Test func manyTreesShareASheetQuickly() {
        let page: LayoutTestPage = Self.page()
        let clock: ContinuousClock = ContinuousClock()
        let time: Duration = clock.measure({
            page.frame.js.run(script: "test", code: """
                n.replaceSync(Array.from({ length: 200 }, function (_, i) { return '.c' + i + ' { width: ' + i + 'px }'; }).join(''));
                for (var i = 0; i < 300; i++) { var h = document.createElement('div'), r = h.attachShadow({ mode: 'open' }); r.adoptedStyleSheets = [n]; document.body.append(h); }
            """)
            page.frame.render()
        })
        #expect(time < .seconds(5))
    }

    // MARK: - Helpers

    private static func page() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><head></head><body><div id=t>x</div></body></html>", rules: "")
        page.frame.setStyleRules(CSSParser("html, body, div, p { display: block }", origin: .userAgent).parse().rules)
        page.frame.setURL(WebURL("https://a.example/"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "document.getElementById('t').style.display = 'block'; var n = new CSSStyleSheet(), k0 = new CSSStyleSheet({ media: 'screen' });")
        page.frame.render()
        return page
    }

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = page()
        return withExtendedLifetime(page, {
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
