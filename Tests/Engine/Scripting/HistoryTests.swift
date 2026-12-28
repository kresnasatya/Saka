import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct HistoryTests {
    // MARK: - pushState

    @Test func pushStateAddsAStepWithoutLoading() async throws {
        try await open { tab, origin in
            run(tab, "window.kept = 1; history.pushState({ n: 1 }, '', '/b?x#y');")
            #expect(value(tab, "[location.href === '\(origin)/b?x#y', history.length, history.state.n, history.state === history.state, kept, log.length].join()") == "true,2,1,true,1,0")
            #expect(tab.url.toString() == origin + "/b?x#y" && tab.canGoBack && !tab.canGoForward)
        }
    }

    @Test(arguments: [
        ("history.pushState(1)", "TypeError"), ("history.pushState(1, '', 'https://other.example/')", "SecurityError"), ("history.pushState(function () {}, '')", "DataCloneError"), ("history.replaceState(1)", "TypeError"),
        ("History()", "TypeError"), ("new History()", "TypeError"), ("History.prototype.back.call({})", "TypeError"),
    ])
    func wrongUseThrowsAndChangesNothing(code: String, expected: String) async throws {
        try await open { tab, origin in
            #expect(value(tab, "var name = 'none'; try { \(code); } catch (e) { name = e.name; } [name, history.length, history.state === null].join()") == "\(expected),1,true")
            #expect(tab.url.toString() == origin + "/")
        }
    }

    @Test func theStateIsACopy() async throws {
        try await open { tab, _ in
            #expect(value(tab, "var s = { a: [1], d: new Date(5) }; history.pushState(s, ''); s.a.push(2); [history.state.a.length, history.state.d.getTime(), history.state === s, location.pathname].join()") == "1,5,false,/")
        }
    }

    // MARK: - back, forward and go

    @Test func backAndForwardKeepThePageAndTellIt() async throws {
        try await open { tab, origin in
            run(tab, "window.kept = 1; history.replaceState('first', ''); history.pushState('second', '', '/b'); history.pushState('third', '', '/c'); history.back(); log.push('later');")
            #expect(value(tab, "[location.pathname, log.join()].join('|')") == "/c|later")
            #expect(await wait(tab, "log.join()", "later,popstate second /b"))
            run(tab, "history.back()")
            #expect(await wait(tab, "log.join()", "later,popstate second /b,popstate first /"))
            run(tab, "history.go(2)")
            #expect(await wait(tab, "log[3]", "popstate third /c"))
            #expect(value(tab, "[kept, history.state, history.length].join()") == "1,third,3")
            #expect(tab.url.toString() == origin + "/c" && !tab.canGoForward)
        }
    }

    @Test func theButtonsOfSakaWorkToo() async throws {
        try await open { tab, origin in
            run(tab, "history.pushState(7, '', '/b')")
            tab.goBack()
            #expect(tab.url.toString() == origin + "/")
            tab.goForward()
            #expect(tab.url.toString() == origin + "/b")
            #expect(await wait(tab, "log.join()", "popstate null /,popstate 7 /b"))
        }
    }

    @Test(arguments: ["history.back()", "history.forward()", "history.go(-5)", "history.go(9)"])
    func thereIsNothingOutsideTheList(code: String) async throws {
        try await open { tab, _ in
            run(tab, "window.kept = 1; \(code)")
            try? await Task.sleep(nanoseconds: 50_000_000)
            #expect(value(tab, "[kept, log.length, location.pathname].join()") == "1,0,/")
        }
    }

    @Test func pushStateRemovesWhatWasForward() async throws {
        try await open { tab, _ in
            run(tab, "history.pushState(1, '', '/b'); history.pushState(2, '', '/c')")
            tab.goBack()
            run(tab, "history.pushState(3, '', '/d')")
            #expect(value(tab, "history.length") == "3" && !tab.canGoForward)
        }
    }

    @Test func goWithoutAStepLoadsThePageAgainWithItsState() async throws {
        try await open { tab, _ in
            run(tab, "history.replaceState({ n: 4 }, '', '/b'); window.kept = 1; history.go();")
            #expect(await wait(tab, "typeof kept + location.pathname + (history.state && history.state.n)", "undefined/b4"))
        }
    }

    // MARK: - Together with real pages

    @Test func aStepOfAnEarlierPageLoadsItAndKeepsItsState() async throws {
        try await open { tab, origin in
            run(tab, "history.pushState({ n: 1 }, '', '/b')")
            tab.load(WebURL(origin + "/other"))
            #expect(await wait(tab, "document.body.id + history.state + history.length", "othernull3"))
            tab.goBack()
            #expect(await wait(tab, "document.body.id + location.pathname + (history.state && history.state.n) + log.length", "b/b10"))
            run(tab, "window.kept = 1")
            tab.goBack()
            #expect(await wait(tab, "log.join()", "popstate null /"))
            #expect(value(tab, "kept + document.body.id") == "1b")
        }
    }

    @Test func aPageStillLoadingDoesNotMixUpTheSteps() async throws {
        try await open { tab, origin in
            tab.load(WebURL(origin + "/slow"))
            run(tab, "history.pushState(1, '', '/b')")
            #expect(await wait(tab, "document.body.id + history.length", "slow3"))
            tab.goBack()
            #expect(await wait(tab, "document.body.id + location.pathname + history.state", "b/b1"))
        }
    }

    @Test func aFrameSharesTheListWithItsPage() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.inner.run(script: "test", code: "var log = []; onpopstate = function (e) { log.push(String(e.state)); }; history.pushState(1, '', '/x'); history.pushState(2, '', '/y');")
            #expect(page.outer.evaluate("history.length") == 3)
            page.outer.run(script: "test", code: "history.back()")
            #expect(await ScriptedSite.wait({ page.inner.evaluate("log.join() + location.pathname") == "1/x" }))
            page.outer.run(script: "test", code: "history.back()")
            #expect(await ScriptedSite.wait({ page.inner.evaluate("log.join() + location.pathname") == "1,null/inner" }))
        }
    }

    // MARK: - Fragments

    @Test func aFragmentIsAStepOfTheSamePage() async throws {
        try await open { tab, origin in
            run(tab, "window.kept = 1; history.replaceState('s', ''); addEventListener('hashchange', function (e) { log.push('hashchange ' + e.oldURL.replace(location.origin, '') + ' ' + e.newURL.replace(location.origin, '') + (e instanceof HashChangeEvent)); }); location.hash = 'x';")
            #expect(await wait(tab, "log.join()", "popstate null /#x,hashchange / /#xtrue"))
            tab.goBack()
            #expect(await wait(tab, "log.slice(2).join() + kept", "popstate s /,hashchange /#x /true1"))
            run(tab, "log = []; location.replace('#z')")
            #expect(await wait(tab, "log.length + location.hash + history.length", "2#z2"))
        }
    }

    @Test func pushStateSendsNoEvents() async throws {
        try await open { tab, _ in
            run(tab, "onhashchange = function () { log.push('hash'); }; history.pushState(1, '', '#a'); history.replaceState(1, '', '#b');")
            try? await Task.sleep(nanoseconds: 50_000_000)
            #expect(value(tab, "log.length") == "0")
        }
    }

    // MARK: - Scrolling

    @Test(arguments: [("auto", 400), ("manual", 100)])
    func theScrollPositionComesBack(mode: String, expected: Int) async throws {
        try await open { tab, _ in
            #expect(value(tab, "history.scrollRestoration = 'nonsense'; var was = history.scrollRestoration; history.scrollRestoration = '\(mode)'; was + history.scrollRestoration") == "auto\(mode)")
            tab.browser?.advanceFrame()
            #expect(await ScriptedSite.wait({ tab.rootFrame.maxScroll > 500 }))
            tab.scrollTo(offset: 400)
            run(tab, "history.pushState(1, '', '/b')")
            #expect(tab.rootFrame.scroll == 400)
            tab.scrollTo(offset: 100)
            tab.goBack()
            #expect(tab.rootFrame.scroll == CGFloat(expected))
        }
    }

    // MARK: - Events

    @Test func theEventsHaveTheirValues() async throws {
        try await open { tab, _ in
            #expect(value(tab, "var p = new PopStateEvent('popstate', { state: 5 }), h = new HashChangeEvent('hashchange', { oldURL: 'a', newURL: 'b' }); [p.state, new PopStateEvent('x').state === null, p.hasUAVisualTransition, h.oldURL + h.newURL, new HashChangeEvent('x').newURL === '', String(history), history instanceof History].join()") == "5,true,false,ab,true,[object History],true")
        }
    }

    // MARK: - Helpers

    private func run(_ tab: BrowserTab, _ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    private func value(_ tab: BrowserTab, _ code: String) -> String? {
        tab.rootFrame.js.engine.setGlobal("__code", .string(code))
        return tab.rootFrame.js.evaluate("String((0, eval)(__code))")
    }

    private func wait(_ tab: BrowserTab, _ code: String, _ expected: String) async -> Bool {
        let isEqual: Bool = await ScriptedSite.wait({ tab.isLoaded && value(tab, code) == expected })
        if !isEqual { Issue.record("\(value(tab, code) ?? "nil") is not \(expected)") }
        return isEqual
    }

    private func open(_ check: (BrowserTab, String) async throws -> Void) async throws {
        func page(_ id: String) -> String {
            return "<html><head><style>body, div { display: block; } div { height: 3000px; }</style></head><body id=\"\(id)\"><div>x</div><script>var log = []; addEventListener('popstate', function (e) { log.push('popstate ' + (e.state === history.state ? e.state : 'other') + ' ' + location.pathname + location.hash); });</script></body></html>"
        }
        let site: ScriptedSite = ScriptedSite(files: ["/": page("home"), "/b": page("b"), "/other": page("other"), "/slow": page("slow")])
        try await site.open { tab in try await check(tab, "https://" + site.url.host) }
    }
}
