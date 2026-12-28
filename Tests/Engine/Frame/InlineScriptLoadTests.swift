import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InlineScriptLoadTests {
    private nonisolated static let hash: String = "'sha256-n9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq/Yc5c='"

    @Test(arguments: [
        (nil, true), ("script-src 'self'", false), ("script-src 'unsafe-inline'", true),
        ("script-src 'nonce-good'", true), ("script-src 'nonce-other'", false), ("script-src \(hash)", true),
    ] as [(String?, Bool)])
    func scriptElements(policy: String?, runs: Bool) async throws {
        let page: String = #"<html><body><script nonce="good">window.ran = true</script></body></html>"#
        try await open(page, policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("window.ran === true") == runs)
        }
    }

    @Test func aBlockedScriptDoesNotStopTheNextOne() async throws {
        let page: String = """
            <html><body><script>window.injected = true</script>
            <script nonce="good">window.ran = true</script></body></html>
            """
        try await open(page, policy: "script-src 'nonce-good'") { tab in
            #expect(tab.rootFrame.js.evaluate("[window.injected === true, window.ran === true].join('|')") == "false|true")
        }
    }

    @Test func theHashCoversTheExactTextOfTheScript() async throws {
        let code: String = "\n  // caf\u{E9} <b> &amp; more\n  if (1 < 2 && true) { window.ran = true }\n"
        let policy: String = "script-src 'sha256-R27V+uf2gOEUShpYe9YQn4onQyJMsbpyAC9MTxNEgM8='"
        try await open("<html><body><script>\(code)</script></body></html>", policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("window.ran === true") == true)
        }
        try await open("<html><body><script>\(code) </script></body></html>", policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("window.ran === true") == false)
        }
    }

    @Test(arguments: [
        (nil, true), ("script-src 'self'", false), ("script-src 'nonce-good'", false), ("script-src 'unsafe-inline'", true),
        ("script-src 'unsafe-inline'; script-src-attr 'none'", false), ("script-src \(hash)", false),
        ("script-src 'unsafe-hashes' \(hash)", true),
    ] as [(String?, Bool)])
    func eventHandlerAttributes(policy: String?, runs: Bool) async throws {
        let page: String = #"<html><body><p id="p" nonce="good" onclick="window.ran = true">x</p></body></html>"#
        try await open(page, policy: policy) { tab in
            tab.rootFrame.js.run(script: "click", code: """
                var listened = false, bubbled = false;
                var p = document.getElementById('p');
                p.addEventListener('click', function () { listened = true; });
                p.parentNode.addEventListener('click', function () { bubbled = true; });
                p.dispatchEvent(new Event('click', { bubbles: true }));
            """)
            #expect(tab.rootFrame.js.evaluate("window.ran === true") == runs)
            #expect(tab.rootFrame.js.evaluate("listened && bubbled") == true)
        }
    }

    @Test func aHandlerSetByAScriptIsNotInlineCode() async throws {
        let page: String = """
            <html><body><script nonce="good">
            var s = document.createElement('script');
            s.nonce = 'good';
            s.src = '/x.js';
            s.onload = function () { window.loaded = true; };
            document.documentElement.appendChild(s);
            </script></body></html>
            """
        try await open(page, policy: "script-src 'nonce-good'") { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.loaded === true") == true }))
        }
    }

    private func open(_ page: String, policy: String?, _ check: (BrowserTab) async throws -> Void) async throws {
        let headers: [String: String] = policy.map({ ["content-security-policy": $0] }) ?? [:]
        try await ScriptedSite(files: ["/": page, "/x.js": "window.external = true"], pageHeaders: headers).open(check)
    }
}
