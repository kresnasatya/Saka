import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ContentSecurityPolicyLoadTests {
    @Test(arguments: [
        ("script-src 'self'", "yes"),
        ("default-src 'none'; script-src 'self'", "yes"),
        ("default-src 'self'; script-src 'none'", "no"),
        ("script-src 'none'", "no"),
        ("img-src 'none'", "yes"),
        ("default-src 'none'", "no"),
        ("script-src 'nonce-good'", "yes"),
        ("script-src 'nonce-other'", "no"),
        ("script-src 'self', script-src 'none'", "no"),
        (";;, ;", "yes"),
    ])
    func scriptsInTheMarkup(policy: String, expected: String) async throws {
        let page: String = #"<html><body><script nonce="good" src="/x.js"></script></body></html>"#
        try await open(page, policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("window.ran === true ? 'yes' : 'no'") == expected)
        }
    }

    @Test(arguments: [("'nonce-good'", "load"), ("'nonce-other'", "error"), ("'nonce-other' 'strict-dynamic'", "load")])
    func scriptsAddedByAScript(sources: String, expected: String) async throws {
        let page: String = """
            <html><body><script nonce="page">
            var outcome = '';
            var s = document.createElement('script');
            s.nonce = 'good';
            s.src = '/x.js';
            s.onload = function () { outcome = 'load'; };
            s.onerror = function () { outcome = 'error'; };
            document.documentElement.appendChild(s);
            </script></body></html>
            """
        try await open(page, policy: "script-src 'nonce-page' \(sources)") { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("outcome !== ''") == true }))
            #expect(tab.rootFrame.js.evaluate("outcome") == expected)
            #expect(tab.rootFrame.js.evaluate("window.ran === true") == (expected == "load"))
        }
    }

    @Test(arguments: [("style-src 'self'", true), ("default-src 'self'; style-src 'none'", false), ("style-src 'nonce-s'", true)])
    func stylesheets(policy: String, applies: Bool) async throws {
        let page: String = #"<html><head><link rel="stylesheet" nonce="s" href="/a.css"></head><body><p>x</p></body></html>"#
        try await open(page, policy: policy) { tab in
            tab.rootFrame.render()
            let p: ElementRef? = treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.tag == "p" })
            #expect((p?.style.computed.text.color == BrowserColor.parse("blue")) == applies)
        }
    }

    @Test(arguments: [("connect-src 'self'", "body"), ("default-src 'self'; connect-src 'none'", "NetworkError")])
    func scriptRequests(policy: String, expected: String) async throws {
        let page: String = "<html><body><p>x</p></body></html>"
        try await open(page, policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("""
                var x = new XMLHttpRequest();
                x.open('GET', '/data.txt', false);
                var got; try { x.send(); got = x.responseText; } catch (e) { got = e.name; }
                got
            """) == expected)
            tab.rootFrame.js.run(script: "test", code: """
                var later = '', y = new XMLHttpRequest();
                y.onload = function () { later = y.responseText; };
                y.onerror = function () { later = 'NetworkError'; };
                y.open('GET', '/data.txt'); y.send();
            """)
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("later") == expected }))
        }
    }

    @Test(arguments: [("script-src 'self'", false), ("script-src 'self' 'unsafe-eval'", true)], ["setTimeout", "setInterval"])
    func stringsGivenToTimers(policy: (String, Bool), timer: String) async throws {
        try await open("<html><body><p>x</p></body></html>", policy: policy.0) { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false, done = false;
                var id = \(timer)("ran = true; clearInterval(id)", 1);
                setTimeout(function () { done = true; }, 100);
            """)
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("done") == true }))
            #expect(tab.rootFrame.js.evaluate("ran") == policy.1)
            #expect(tab.rootFrame.js.evaluate("id > 0") == policy.1)
        }
    }

    @Test func thePolicyDoesNotFollowToTheNextPage() async throws {
        let site: ScriptedSite = ScriptedSite(
            files: [
                "/": "<html><body><p>x</p></body></html>", "/next": #"<html><body><script src="/x.js"></script></body></html>"#,
                "/x.js": "window.ran = true",
            ],
            pageHeaders: ["content-security-policy": "script-src 'none'"]
        )
        try await site.open { tab in
            tab.load(WebURL("https://\(site.url.host)/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.ran === true") == true }))
        }
    }

    private func open(_ page: String, policy: String, _ check: (BrowserTab) async throws -> Void) async throws {
        let site: ScriptedSite = ScriptedSite(
            files: ["/": page, "/x.js": "window.ran = true", "/a.css": "p { color: blue }", "/data.txt": "body"],
            pageHeaders: ["content-security-policy": policy]
        )
        try await site.open(check)
    }
}
