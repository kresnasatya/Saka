import Testing

@testable import Engine

// CSSOM View §4.2
@Suite(.serialized)
@MainActor
struct MatchMediaTests {
    private static let watch: String = "function note(name) { return function (e) { log.push(name + ':' + e.matches); }; } "

    @Test(arguments: [
        ("matchMedia('(min-width: 100px)').matches", "true"), ("matchMedia('(max-width: 100px)').matches", "false"), ("matchMedia('').matches", "true"), ("matchMedia('print').matches", "false"),
        ("matchMedia('(orientation: landscape)').matches", "true"), ("matchMedia('(prefers-color-scheme: dark)').matches", "false"), ("matchMedia('(').matches", "false"),
        ("matchMedia('(width: ' + innerWidth + 'px) and (height: ' + innerHeight + 'px)').matches", "true"),
        ("matchMedia('(resolution: ' + devicePixelRatio + 'dppx)').matches", "true"), ("matchMedia('(-webkit-min-device-pixel-ratio: ' + (devicePixelRatio + 1) + ')').matches", "false"),
        ("var m = matchMedia('screen'); [m instanceof MediaQueryList, m instanceof EventTarget, m !== matchMedia('screen'), m.onchange, String(m)].join()", "true,true,true,,[object MediaQueryList]"),
        ("try { matchMedia(); } catch (e) { e.name }", "TypeError"), ("try { new MediaQueryList(); } catch (e) { e.name }", "TypeError"),
        ("try { MediaQueryList.prototype.matches; } catch (e) { e.name }", "TypeError"), ("matchMedia(null).media", "null"),
        ("var e = new MediaQueryListEvent('change', { media: 'x', matches: 1 }); [e.type, e.media, e.matches, e instanceof Event, new MediaQueryListEvent('a').media === ''].join()", "change,x,true,true,true"),
    ])
    func aScriptCanAsk(code: String, expected: String) async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            #expect(page.value(code) == expected)
        })
    }

    // CSSOM §4.2 "serialize a media query"
    @Test(arguments: [
        ("(MIN-WIDTH:600px)", "(min-width: 600px)"), ("  screen   and ( min-width : 1px ) ", "screen and (min-width: 1px)"), ("all and (min-width: 1px)", "(min-width: 1px)"), ("ALL", "all"),
        ("print,screen", "print, screen"), ("&", "not all"), ("screen, (, print", "screen, not all"), ("", ""), ("not all and (hover)", "not all and (hover)"),
        ("(width>=600px)", "(width >= 600px)"), ("(100px<width<=200px)", "(100px < width <= 200px)"), ("/* a */ screen", "screen"), ("not (hover)", "not (hover)"),
    ])
    func theTextIsTidy(query: String, expected: String) async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            #expect(page.value("matchMedia('\(query)').media") == expected)
        })
    }

    @Test func aChangeIsReportedOnceAndInOrder() async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            page.run(Self.watch + """
                var a = matchMedia('(max-width: 500px)'), b = matchMedia('(min-width: 1px)'), c = matchMedia('(max-width: 600px)');
                c.onchange = note('c'); a.addEventListener('change', note('a')); b.addListener(note('b')); a.addListener(note('old'));
                a.addEventListener('change', function (e) { log.push([e.type, e.media, e.isTrusted, e.target === a, e instanceof MediaQueryListEvent].join()); });
                """)
            #expect(await page.log(after: "") == "")
            page.tab.browser?.resize(to: Size(width: 400, height: 600))
            await page.draw()
            #expect(page.value("log.join(' ')") == "a:true old:true change,(max-width: 500px),true,true,true c:true")
            #expect(await page.log(after: "") == "")
            page.tab.browser?.resize(to: Size(width: 550, height: 600))
            await page.draw()
            #expect(page.value("log.join(' ')") == "a:false old:false change,(max-width: 500px),true,true,true")
        })
    }

    @Test func aRemovedListenerHearsNothing() async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            page.run(Self.watch + "var a = matchMedia('(max-width: 500px)'), f = note('f'); a.addListener(f); a.addListener(null); a.removeListener(f); a.onchange = f; a.onchange = null;")
            page.tab.browser?.resize(to: Size(width: 400, height: 600))
            #expect(await page.log(after: "") == "")
            #expect(page.value("a.matches") == "true")
        })
    }

    @Test func aChangeOfTheColorsIsReported() async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            page.run(Self.watch + "matchMedia('(prefers-color-scheme: dark)').onchange = note('dark');")
            page.tab.prefersDark = true
            await page.draw()
            #expect(page.value("log.join(' ')") == "dark:true")
        })
    }

    @Test func aListNobodyHoldsStillReports() async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            page.run(Self.watch + "(function () { matchMedia('(max-width: 500px)').addListener(note('a')); })(); for (var i = 0; i < 3000; i++) matchMedia('(max-width: 1px)');")
            for _ in 0..<3 {
                page.run("for (var j = 0, junk = []; j < 60000; j++) junk.push({ j: j }); junk = null;")
                await page.draw()
            }
            page.tab.browser?.resize(to: Size(width: 400, height: 600))
            await page.draw()
            #expect(page.value("log.join(' ')") == "a:true")
        })
    }

    @Test func anErrorOfAListenerStopsNoOther() async throws {
        try await ObservedPage.open("<p>text</p>", { (page: ObservedPage) -> Void in
            page.run(Self.watch + "matchMedia('(max-width: 500px)').onchange = function () { throw new Error('x'); }; matchMedia('(max-width: 500px)').onchange = note('b');")
            page.tab.browser?.resize(to: Size(width: 400, height: 600))
            await page.draw()
            #expect(page.value("log.join(' ')") == "b:true")
        })
    }

    @Test func anIframeHasItsOwnSize() async throws {
        let body: String = "<iframe id=f width=300 height=100 src=\"/inner\"></iframe>"
        try await ObservedPage.open(body, files: ["/inner": "<html><body>x</body></html>"], { (page: ObservedPage) -> Void in
            _ = await ScriptedSite.wait({ page.tab.allFrames.count == 2 && page.tab.allFrames.allSatisfy({ $0.loaded }) })
            await page.draw()
            #expect(page.value("var w = id('f').contentWindow; [w.matchMedia('(width: 300px)').matches, matchMedia('(width: 300px)').matches].join()") == "true,false")
        })
    }
}
