import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LocalStorageScriptTests {
    private static let tryCall: String = "function attempt(f) { try { f(); return 'none'; } catch (e) { return e.name; } }"

    // MARK: - Methods

    @Test func itemsAreStoredAsText() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.setItem('n', 5);
            localStorage.setItem('none', null);
            [localStorage.getItem('n') === '5', localStorage.getItem('none') === 'null', localStorage.getItem('x') === null,
             localStorage.length, localStorage.key(0), localStorage.key(1), localStorage.key(2) === null, localStorage.key(-1) === null].join('|')
        """) == "true|true|true|2|n|none|true|true")
    }

    @Test func removingAndClearing() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.setItem('a', '1'); localStorage.setItem('b', '2'); localStorage.setItem('c', '3');
            localStorage.removeItem('a'); localStorage.removeItem('missing');
            var seen = [localStorage.length, localStorage.key(0)];
            localStorage.clear();
            seen.push(localStorage.length, localStorage.getItem('b') === null);
            seen.join('|')
        """) == "2|b|0|true")
    }

    @Test(arguments: ["''", "'a%20b%'", "'%u0041'", "'\\u00e9'", "'e\\u0301'", "'\\ud83d\\ude00'", "'\\ud83d'", "'a\\u0000b\\r\\n'"])
    func anyTextComesBackUnchanged(text: String) {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.setItem(\(text), \(text));
            String(localStorage.getItem(\(text)) === \(text) && localStorage.key(0) === \(text))
        """) == "true")
    }

    @Test func keysThatOnlyLookEqualStaySeparate() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("localStorage.setItem('\\u00e9', 1); localStorage.setItem('e\\u0301', 2); localStorage.length") == 2)
    }

    @Test func missingArgumentsThrow() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            ['getItem', 'setItem', 'removeItem', 'key'].map(function (name) {
                return attempt(function () { localStorage[name](); });
            }).join('|')
        """) == "TypeError|TypeError|TypeError|TypeError")
    }

    // MARK: - Properties

    @Test func itemsWorkAsProperties() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.theme = 'dark';
            localStorage['x'] = 1;
            var seen = [localStorage.getItem('theme'), localStorage.x === '1', localStorage.missing === undefined,
                'theme' in localStorage, 'missing' in localStorage, Object.keys(localStorage).join(','),
                JSON.stringify(localStorage), localStorage.hasOwnProperty('theme')];
            delete localStorage.theme;
            seen.push(localStorage.getItem('theme') === null, localStorage instanceof Storage, window.localStorage === localStorage);
            seen.join('|')
        """) == #"dark|true|true|true|false|theme,x|{"theme":"dark","x":"1"}|true|true|true|true"#)
    }

    @Test func anItemNamedLikeAMethodDoesNotReplaceIt() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.setItem('getItem', 'a');
            localStorage.length = 'b';
            [typeof localStorage.getItem, localStorage.length, localStorage.getItem('getItem'), localStorage.getItem('length'),
             Object.keys(localStorage).length].join('|')
        """) == "function|2|a|b|0")
    }

    // MARK: - Who sees what

    @Test func pagesOfOneSiteShareAndOthersDoNot() {
        let site: String = Self.newSite()
        let first: LayoutTestPage = makePage(site + "/a")
        let second: LayoutTestPage = makePage(site.uppercased().replacingOccurrences(of: "HTTPS", with: "https") + "/b?c#d")
        let others: [LayoutTestPage] = [
            makePage(site + ":8443/a"), makePage(site.replacingOccurrences(of: "https", with: "http")), makePage(Self.newSite()),
        ]
        first.frame.js.run(script: "set", code: "localStorage.setItem('k', 'v')")

        #expect(second.frame.js.evaluate("localStorage.getItem('k')") == "v")
        for other in others {
            #expect(other.frame.js.evaluate("String(localStorage.getItem('k'))") == "null")
        }
    }

    @Test(arguments: ["about:blank", "data:text/html,x"])
    func aPageWithoutAnOriginIsRefused(address: String) {
        #expect(makePage(address).frame.js.evaluate("attempt(function () { localStorage; })") == "SecurityError")
    }

    @Test func aFullStoreThrowsAndKeepsTheOldValue() {
        let page: LayoutTestPage = makePage(Self.newSite())
        #expect(page.frame.js.evaluate("""
            localStorage.setItem('k', 'old');
            var big = new Array(5 * 1024 * 1024 + 1).join('x');
            [attempt(function () { localStorage.setItem('k', big); }), attempt(function () { localStorage.k = big; }),
             localStorage.getItem('k'), localStorage.length].join('|')
        """) == "QuotaExceededError|QuotaExceededError|old|1")
    }

    // MARK: - storage event

    @Test func otherPagesOfTheSiteHearAboutEveryChange() async {
        let site: String = Self.newSite()
        let listen: String = """
            var log = [];
            window.addEventListener('storage', function (e) {
                log.push([e.key, e.oldValue, e.newValue, e.url.slice(-2), e.storageArea === localStorage].map(String).join(','));
            });
            """
        let writer: LayoutTestPage = makePage(site + "/w")
        let reader: LayoutTestPage = makePage(site + "/r")
        let stranger: LayoutTestPage = makePage(Self.newSite())
        for page in [writer, reader, stranger] { page.frame.js.run(script: "listen", code: listen) }

        writer.frame.js.run(script: "change", code: """
            localStorage.setItem('\\u00e9', 'one');
            localStorage.setItem('\\u00e9', 'one');
            localStorage.setItem('\\u00e9', 'two');
            localStorage.removeItem('\\u00e9');
            localStorage.removeItem('\\u00e9');
            localStorage.clear();
            localStorage.a = 1;
            localStorage.clear();
            """)

        #expect(await ScriptedSite.wait({ reader.frame.js.evaluate("log.length >= 5") == true }))
        #expect(reader.frame.js.evaluate("log.join(' ')") ==
            "é,null,one,/w,true é,one,two,/w,true é,two,null,/w,true a,null,1,/w,true null,null,null,/w,true")
        #expect(writer.frame.js.evaluate("log.length") == 0)
        #expect(stranger.frame.js.evaluate("log.length") == 0)
    }

    @Test func theOtherTabHearsAboutAChangeAndTheWritingPageDoesNot() async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": "<html><body></body></html>"])
        let listen: String = "var log = []; window.addEventListener('storage', function (e) { log.push(e.key + '=' + e.newValue); });"
        try await site.open { (writer: BrowserTab) in
            let reader: BrowserTab = try await site.openAnotherTab(of: writer)
            for tab: BrowserTab in [writer, reader] { tab.rootFrame.js.run(script: "listen", code: listen) }
            writer.rootFrame.js.run(script: "change", code: "localStorage.setItem('k', 'v');")
            #expect(await ScriptedSite.wait({ reader.rootFrame.js.evaluate("log.length >= 1") == true }))
            #expect(reader.rootFrame.js.evaluate("log.join()") == "k=v")
            #expect(writer.rootFrame.js.evaluate("log.length") == 0)
            writer.rootFrame.js.run(script: "clean", code: "localStorage.clear();")
        }
    }

    // MARK: - Helpers

    private static func newSite() -> String {
        return "https://storage-\(UUID().uuidString.lowercased()).example"
    }

    private func makePage(_ address: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL(address))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "helper", code: Self.tryCall)
        return page
    }
}
