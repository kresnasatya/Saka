import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptOrderTests {
    private nonisolated static let start: String = "<script>var log = [];</script>"

    // MARK: - In the order of the page

    @Test func aFileUsesWhatAnInlineScriptAboveItMade() async throws {
        try await open("<script>var made = 'made';</script><script src=/use.js></script>", files: ["/use.js": "var used = made;"]) { js in
            #expect(js.evaluate("window.used") == "made")
        }
    }

    @Test func inlineScriptsAndFilesTakeTurns() async throws {
        let body: String = "\(Self.start)<script src=/a.js></script><script>log.push('one')</script><script src=/b.js></script><script>log.push('two')</script>"
        try await open(body, files: Self.files("a", "b")) { js in
            #expect(js.evaluate("log.join()") == "a,one,b,two")
        }
    }

    @Test func anInlineScriptIgnoresAsyncAndDefer() async throws {
        let body: String = "\(Self.start)<script async>log.push('async')</script><script defer>log.push('defer')</script><script>log.push('last')</script>"
        try await open(body) { js in
            #expect(js.evaluate("log.join()") == "async,defer,last")
        }
    }

    @Test func theFirstScriptFindsAnElementByItsID() async throws {
        try await open("<p id=part></p><script src=/a.js></script>", files: ["/a.js": "var found = window.part === document.querySelector('p');"]) { js in
            #expect(js.evaluate("found") == true)
        }
    }

    @Test func everyScriptIsTheCurrentOne() async throws {
        let code: String = "log.push(document.currentScript.id);"
        let body: String = "\(Self.start)<script id=x async src=/x.js></script><script id=y defer src=/y.js></script><script id=z>\(code)</script>"
        try await open(body, files: ["/x.js": code, "/y.js": code]) { js in
            #expect(js.evaluate("log.join() + document.currentScript") == "z,y,xnull")
        }
    }

    // MARK: - Files that wait

    @Test func filesThatWaitRunAfterTheScriptsBelowThem() async throws {
        let body: String = "\(Self.start)<script async src=/x.js></script><script defer src=/a.js></script><script defer src=/b.js></script><script async defer src=/y.js></script><script>log.push('inline')</script>"
        try await open(body, files: Self.files("a", "b", "x", "y")) { js in
            #expect(js.evaluate("log.slice(0, 3).join()") == "inline,a,b")
            #expect(js.evaluate("log.slice(3).sort().join()") == "x,y")
        }
    }

    @Test(arguments: ["", "defer", "async"])
    func aBrokenFileDoesNotStopTheOthers(kind: String) async throws {
        let body: String = """
            <script>var log = []; function note(event) { log.push(event.type + event.target.id); }</script>
            <script id=1 \(kind) src=/missing.js onload='note(event)' onerror='note(event)'></script><script id=2 \(kind) src=/throws.js onload='note(event)' onerror='note(event)'></script>
            <script id=3 \(kind) src=/a.js onload='note(event)' onerror='note(event)'></script>
            """
        let files: [String: String] = Self.files("a").merging(["/throws.js": "log.push('throws'); throw new Error('expected by ScriptOrderTests')"], uniquingKeysWith: { $1 })
        try await open(body, files: files) { js in
            #expect(js.evaluate("log.join()") == "error1,throws,load2,a,load3")
        }
    }

    // MARK: - Readiness

    // HTML §13.2.7 "the end"
    @Test func everyKindRunsInItsOwnPartOfTheLoading() async throws {
        let body: String = """
            <script>
            var log = []; function note(name) { log.push(name + ' ' + document.readyState); }
            document.addEventListener('readystatechange', function () { note('state'); });
            document.addEventListener('DOMContentLoaded', function () { note('parsed'); });
            addEventListener('load', function () { note('load'); });
            </script>
            <script async src=/x.js></script><script defer src=/a.js></script><script src=/b.js></script><script defer src=/c.js></script><script>note('inline')</script>
            """
        let files: [String: String] = Dictionary(uniqueKeysWithValues: ["a", "b", "c", "x"].map({ ("/\($0).js", "note('\($0)');") }))
        try await open(body, files: files) { js in
            #expect(js.evaluate("log.join()") == [
                "b loading", "inline loading", "state interactive", "a interactive", "c interactive", "parsed interactive", "x interactive", "state complete", "load complete",
            ].joined(separator: ","))
        }
    }

    // The page has three ways to make its widget, as https://debug.challenges.cloudflare.com does.
    @Test func aPageThatWaitsForAnAsyncFileMakesOneWidget() async throws {
        let body: String = """
            <script async defer src=/api.js></script>
            <script>
            var made = 0, widget = null;
            function render() { made += 1; widget = made; }
            function setTheme() { if (widget !== null && window.api) render(); }
            window.onAPI = render;
            if (window.api) render();
            if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', setTheme); else setTheme();
            </script>
            """
        try await open(body, files: ["/api.js": "window.api = {}; if (window.onAPI) onAPI();"]) { js in
            #expect(js.evaluate("made") == 1)
        }
    }

    // HTML §8.4.1 "document open steps"
    @Test(arguments: [
        ("<script>document.addEventListener('readystatechange', replace);</script>", ""),
        ("<script defer src=/r.js></script>", "replaced"),
        ("<script>document.addEventListener('DOMContentLoaded', replace);</script>", "a"),
        ("<script async src=/r.js></script>", "a,replaced"),
    ])
    func aReplacedPageRunsNothingMore(script: String, expected: String) async throws {
        let body: String = """
            <script>var log = []; function replace() { document.open(); document.write('<p>new</p>'); } addEventListener('load', function () { log.push('load'); });</script>
            \(script)<script defer src=/a.js></script><script async src=/x.js></script>
            """
        try await open(body, files: Self.files("a", "x").merging(["/r.js": "log.push('replaced'); replace();"], uniquingKeysWith: { $1 })) { js in
            #expect(js.evaluate("log.join()") == expected)
            #expect(js.evaluate("document.body.innerHTML") == "<p>new</p>")
        }
    }

    // MARK: - Writing into the page

    @Test(arguments: [("", "<b>x</b>"), ("defer", ""), ("async", "")])
    func onlyAFileThatThePageWaitsForWrites(kind: String, expected: String) async throws {
        try await open("<div><script \(kind) src=/w.js></script></div>", files: ["/w.js": "var ran = true; document.write('<b>x</b>');"]) { js in
            #expect(js.evaluate("ran") == true)
            #expect(js.evaluate("Array.from(document.querySelectorAll('b'), function (b) { return b.outerHTML; }).join()") == expected)
        }
    }

    // MARK: - Other pages

    @Test func aPageInAFrameHasTheSameOrder() async throws {
        let inner: String = "\(Self.start)<script async src=/x.js></script><script>log.push('inline')</script><script src=/a.js></script>"
        try await IframePage.open(.sameOrigin, files: Self.files("a", "x").merging(["/inner": "<html><body>\(inner)</body></html>"], uniquingKeysWith: { $1 })) { page in
            #expect(page.inner.evaluate("log.join()") == "inline,a,x")
        }
    }

    // MARK: - Helpers

    private nonisolated static func files(_ names: String...) -> [String: String] {
        return Dictionary(uniqueKeysWithValues: names.map({ ("/\($0).js", "log.push('\($0)');") }))
    }

    private func open(_ body: String, files: [String: String] = [:], _ check: (JSRuntime) async throws -> Void) async throws {
        let page: [String: String] = ["/": "<html><head></head><body>\(body)</body></html>"]
        try await ScriptedSite(files: page.merging(files, uniquingKeysWith: { _, new in new })).open { tab in try await check(tab.rootFrame.js) }
    }
}
