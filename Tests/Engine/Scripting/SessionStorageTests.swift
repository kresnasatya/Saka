import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SessionStorageTests {
    // MARK: - Separate from localStorage

    @Test func theTwoStoresDoNotMix() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            sessionStorage.setItem('k', 'session'); localStorage.setItem('k', 'local'); sessionStorage.only = 1;
            var seen = [sessionStorage.k, localStorage.k, localStorage.only === undefined, sessionStorage.length, localStorage.length,
                Object.keys(sessionStorage).join(','), sessionStorage.key(1), sessionStorage instanceof Storage, sessionStorage !== localStorage];
            sessionStorage.clear();
            seen.push(sessionStorage.length, localStorage.length);
            seen.join('|')
        """) == "session|local|true|2|1|k,only|only|true|true|0|1")
    }

    @Test func sharedMethodsActOnTheStoreTheyAreCalledOn() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            Storage.prototype.setItem.call(sessionStorage, 'a', '1');
            var error = 'none';
            try { Storage.prototype.getItem.call({}, 'a'); } catch (e) { error = e.name; }
            [sessionStorage.getItem('a'), localStorage.getItem('a') === null, error].join('|')
        """) == "1|true|TypeError")
    }

    @Test func aFullStoreLeavesTheOtherUsable() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            var big = new Array(5 * 1024 * 1024).join('x');
            var error = 'none';
            sessionStorage.a = big;
            try { sessionStorage.bb = '1'; } catch (e) { error = e.name; }
            localStorage.bb = '1';
            [error, sessionStorage.length, localStorage.bb].join('|')
        """) == "QuotaExceededError|1|1")
    }

    @Test(arguments: ["about:blank", "data:text/html,x"])
    func aPageWithoutAnOriginIsRefused(address: String) {
        #expect(makePage(address).frame.js.evaluate("""
            var error = 'none'; try { sessionStorage; } catch (e) { error = e.name; } error
        """) == "SecurityError")
    }

    // MARK: - One tab, one site

    @Test func anotherTabStartsEmpty() {
        let site: String = Self.newSite()
        let first: LayoutTestPage = makePage(site)
        let second: LayoutTestPage = makePage(site)
        first.frame.js.run(script: "set", code: "sessionStorage.k = 'v'")
        #expect(second.frame.js.evaluate("String(sessionStorage.getItem('k'))") == "null")
    }

    @Test func aFrameSharesTheStoreOnlyWithItsOwnSite() {
        let site: String = Self.newSite()
        let page: LayoutTestPage = makePage(site)
        page.frame.js.run(script: "set", code: "sessionStorage.k = 'v'")
        #expect(makeFrame(in: page, site + "/frame").js.evaluate("sessionStorage.k") == "v")
        #expect(makeFrame(in: page, Self.newSite()).js.evaluate("String(sessionStorage.k)") == "undefined")
    }

    @Test func itemsSurviveNavigationReloadAndAVisitElsewhere() async throws {
        let page: String = "<html><body><p>x</p></body></html>"
        let site: ScriptedSite = ScriptedSite(files: ["/": page, "/next": page])
        try await site.open { tab in
            let home: String = "https://\(site.url.host)"
            tab.rootFrame.js.run(script: "set", code: "sessionStorage.k = 'v'")

            for (address, expected) in [(home + "/next", "v"), (Self.newSite() + "/", "undefined"), (home + "/", "v")] {
                tab.load(WebURL(address))
                #expect(await ScriptedSite.wait({ tab.url.toString() == address && !tab.isLoading }))
                #expect(tab.rootFrame.js.evaluate("String(sessionStorage.k)") == expected)
            }

            tab.rootFrame.js.run(script: "mark", code: "window.old = true")
            tab.reload()
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.old === undefined") == true }))
            #expect(tab.rootFrame.js.evaluate("sessionStorage.k") == "v")
        }
    }

    // MARK: - storage event

    @Test func onlyFramesOfTheSameTabHearAboutAChange() async {
        let site: String = Self.newSite()
        let page: LayoutTestPage = makePage(site)
        let otherTab: LayoutTestPage = makePage(site)
        let frame: Frame = makeFrame(in: page, site + "/frame")
        for listener in [page.frame, otherTab.frame, frame] {
            listener.js.run(script: "listen", code: """
                var log = [];
                window.addEventListener('storage', function (e) {
                    log.push(e.key + (e.storageArea === sessionStorage ? ':session' : e.storageArea === localStorage ? ':local' : ':none'));
                });
                """)
        }

        page.frame.js.run(script: "set", code: "sessionStorage.a = 1; localStorage.b = 1")

        #expect(await ScriptedSite.wait({ frame.js.evaluate("log.length") == 2 && otherTab.frame.js.evaluate("log.length") == 1 }))
        #expect(frame.js.evaluate("log.join('|')") == "a:session|b:local")
        #expect(otherTab.frame.js.evaluate("log.join('|')") == "b:local")
        #expect(page.frame.js.evaluate("log.length") == 0)
    }

    // MARK: - Helpers

    private static func newSite() -> String {
        return "https://session-\(UUID().uuidString.lowercased()).example"
    }

    private func makePage(_ address: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL(address))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private func makeFrame(in page: LayoutTestPage, _ address: String) -> Frame {
        let frame: Frame = Frame(tab: page.tab.content, parentID: page.frame.links.id, element: nil, frameWidth: 100, frameHeight: 100)
        frame.setURL(WebURL(address))
        frame.setJSRuntime(JSRuntime(frame: frame))
        return frame
    }
}
