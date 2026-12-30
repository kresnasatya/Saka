import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.1
@Suite(.serialized)
@MainActor
struct ScriptAsyncTests {
    // MARK: - Scripts made by a script

    @Test(arguments: [
        ("[s.async, s.hasAttribute('async'), s.defer]", "true,false,false"), ("s.async = false; [s.async, s.hasAttribute('async')]", "false,false"),
        ("s.async = 1; [s.async, s.getAttribute('async') === '']", "true,true"), ("s.async = true; s.removeAttribute('async'); s.async", "false"),
        ("s.setAttribute('ASYNC', 'x'); s.async = false; [s.async, s.hasAttribute('async')]", "false,false"), ("s.removeAttribute('async'); s.async", "true"),
        ("s.defer = 1; [s.defer, s.getAttribute('defer') === '', s.async]", "true,true,true"), ("s.defer = true; s.defer = false; s.hasAttribute('defer')", "false"),
        ("['async' in document.createElement('p'), 'defer' in document.createElement('p')]", "false,false"),
    ])
    func aNewScriptIsAsync(code: String, expected: String) {
        #expect(Self.value(of: "var s = document.createElement('script'); " + code) == expected)
    }

    // HTML §4.12.1, the cloning steps: a copy is a new element, so only its attributes are the same.
    @Test(arguments: [
        ("s.async = false; s.cloneNode().async", "true"), ("s.async = true; var c = s.cloneNode(); c.removeAttribute('async'); c.async", "false"),
        ("s.async = false; var b = document.createElement('div'); b.append(s); [b.cloneNode(true).firstChild.async, b.firstChild.async]", "true,false"),
        ("var d = document.implementation.createHTMLDocument(''); [d.createElement('script').async, d.importNode(s).async, d.adoptNode(s).async]", "true,true,true"),
    ])
    func aCopyIsAsyncAgain(code: String, expected: String) {
        #expect(Self.value(of: "var s = document.createElement('script'); " + code) == expected)
    }

    // MARK: - Scripts of a parser

    @Test(arguments: [
        ("var b = document.createElement('div'); b.innerHTML = '<script></script><script async></script>'; [b.firstChild.async, b.lastChild.async]", "false,true"),
        ("var d = new DOMParser().parseFromString('<script>1</script><script type=text/x></script><script async type=text/x></script>', 'text/html'); Array.from(d.scripts, function (s) { return s.async; })", "false,true,true"),
    ])
    func aParsedScriptFollowsItsAttribute(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // HTML §4.12.1.1 "prepare the script element": one that the parser could not run is async from then on.
    @Test func aScriptOfThePageIsAsyncOnlyWhenItDidNotRun() async throws {
        let body: String = """
            <script>var early = document.scripts[1].async;</script><script type=application/json>{}</script><script></script><script src=/x.js></script><script async src=/y.js></script><script defer src=/x.js></script>\
            <script type=module>1</script><script type=importmap>{}</script><script>document.write('<script>1</scr' + 'ipt><script type=text/x>1</scr' + 'ipt>');</script>
            """
        try await ScriptedSite(files: ["/": "<html><body>\(body)</body></html>", "/x.js": "1", "/y.js": "1"]).open { tab in
            #expect(tab.rootFrame.js.evaluate("early + ':' + Array.from(document.scripts, function (s) { return s.async ? 1 : 0; }).join('')") == "true:01101000001")
        }
    }

    // MARK: - Another page

    @Test func aScriptKeepsItsSettingInAnotherPage() async throws {
        try await ScriptedSite(files: ["/": "<html><body><iframe></iframe></body></html>"]).open { tab in
            #expect(tab.rootFrame.js.evaluate("""
                var d = document.querySelector('iframe').contentDocument, a = d.createElement('script'), b = d.createElement('script'); b.async = false;
                [document.adoptNode(a).async, document.adoptNode(b).async].join()
            """) == "true,false")
        }
    }

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, { () -> String? in
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("(function () { try { return String((0, eval)(__code)); } catch (error) { return String(error); } })()")
        })
    }
}
