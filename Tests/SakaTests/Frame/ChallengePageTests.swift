import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct ChallengePageTests {
    @Test func theInlineScriptLoadsTheMainScriptAndRestoresTheAddress() async throws {
        try await open(nonce: "good") { tab, origin in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.restored === true") == true }))
            #expect(tab.rootFrame.js.evaluate("addressWhileRunning") == origin + "/docs?__cf_chl_rt_tk=token")
            #expect(tab.rootFrame.js.evaluate("[_cf_chl_opt.cOgUQuery, _cf_chl_opt.cOgUHash].join('|')") == "?v=1|")
            #expect(tab.url.toString() == origin + "/docs?v=1")
        }
    }

    @Test func aWrongNonceKeepsTheMainScriptOut() async throws {
        try await open(nonce: "wrong") { tab, _ in
            #expect(tab.rootFrame.js.evaluate("typeof addressWhileRunning") == "undefined")
        }
    }

    private func open(nonce: String, _ check: (BrowserTab, String) async throws -> Void) async throws {
        let page: String = """
            <!DOCTYPE html><html lang="en-US"><head><title>Just a moment...</title></head><body>
            <script nonce="good">(function(){window._cf_chl_opt = {cType: 'managed'};
            var a = document.createElement('script');a.nonce = '\(nonce)';
            a.src = '/cdn-cgi/challenge-platform/main.js?ray=1';
            window._cf_chl_opt.cOgUHash = location.hash === '' && location.href.indexOf('#') !== -1 ? '#' : location.hash;
            window._cf_chl_opt.cOgUQuery = location.search === '' && location.href.slice(0, location.href.length - window._cf_chl_opt.cOgUHash.length).indexOf('?') !== -1 ? '?' : location.search;
            if (window.history && window.history.replaceState) {
            var ogU = location.pathname + window._cf_chl_opt.cOgUQuery + window._cf_chl_opt.cOgUHash;
            history.replaceState(null, null, "/docs?__cf_chl_rt_tk=token" + window._cf_chl_opt.cOgUHash);
            a.onload = function() {history.replaceState(null, null, ogU); window.restored = true;}}
            document.getElementsByTagName('head')[0].appendChild(a);}());</script>
            </body></html>
            """
        let site: ScriptedSite = ScriptedSite(
            path: "/docs?v=1",
            files: ["/docs?v=1": page, "/cdn-cgi/challenge-platform/main.js?ray=1": "window.addressWhileRunning = location.href"],
            pageHeaders: [
                "content-security-policy":
                    "default-src 'none'; script-src 'nonce-good' 'unsafe-eval' https://challenges.example.com; script-src-attr 'none'; worker-src blob:",
            ]
        )
        try await site.open { tab in try await check(tab, "https://" + site.url.host) }
    }
}
