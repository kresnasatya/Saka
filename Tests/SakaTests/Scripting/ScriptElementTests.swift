import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptElementTests {
    // MARK: - Properties

    @Test func srcReadsAsAFullAddressAndWritesTheAttribute() async throws {
        try await open(body: #"<script id="s" src="data.js" type="text/plain"></script><img id="none">"#) { tab in
            #expect(tab.rootFrame.js.evaluate("document.getElementById('s').src === location.href + 'data.js'") == true)
            #expect(tab.rootFrame.js.evaluate("document.getElementById('none').src") == "")
            #expect(tab.rootFrame.js.evaluate("""
                var fresh = document.createElement('script');
                fresh.src = '/x.js';
                fresh.getAttribute('src')
            """) == "/x.js")
        }
    }

    @Test func nonceStartsFromTheAttributeAndSettingItLeavesTheAttributeAlone() async throws {
        try await open(body: #"<script id="s" nonce="one"></script><p id="p">x</p>"#) { tab in
            #expect(tab.rootFrame.js.evaluate("""
                var s = document.getElementById('s');
                var seen = [document.getElementById('p').nonce === '', s.nonce];
                s.nonce = 'two';
                seen.push(document.getElementById('s').nonce, s.getAttribute('nonce'));
                s.setAttribute('nonce', 'three');
                seen.push(s.nonce);
                seen.join('|')
            """) == "true|one|two|one|three")
        }
    }

    @Test func appendChildReturnsTheChild() async throws {
        try await open(body: #"<div id="box"></div>"#) { tab in
            #expect(tab.rootFrame.js.evaluate("""
                var p = document.createElement('p');
                p.id = 'fresh';
                document.getElementById('box').appendChild(p).id
            """) == "fresh")
        }
    }

    // MARK: - Running

    @Test func settingSrcOnAConnectedScriptRunsItOnce() async throws {
        let body: String = """
            <div id="box"></div><script>
            var runs = 0;
            var s = document.createElement('script');
            document.getElementById('box').appendChild(s);
            s.src = '/count.js';
            s.src = '/count.js?again';
            </script>
            """
        try await open(body: body, files: ["/count.js": "runs += 1", "/count.js?again": "runs += 10"]) { tab in
            #expect(tab.rootFrame.js.evaluate("runs") == 1)
        }
    }

    @Test func aScriptInADetachedTreeWaitsUntilItIsConnected() async throws {
        let body: String = """
            <div id="box"></div><script>
            var runs = 0;
            var loose = document.createElement('div');
            var s = document.createElement('script');
            s.src = '/count.js';
            loose.appendChild(s);
            var before = runs;
            document.getElementById('box').appendChild(loose);
            </script>
            """
        try await open(body: body, files: ["/count.js": "runs += 1"]) { tab in
            #expect(tab.rootFrame.js.evaluate("[before, runs].join('|')") == "0|1")
        }
    }

    // MARK: - Events

    @Test func loadFiresAfterTheScriptRanEvenWhenTheHandlerIsSetLate() async throws {
        let body: String = """
            <div id="box"></div><script>
            var log = [];
            var s = document.createElement('script');
            s.src = '/x.js';
            document.getElementById('box').appendChild(s);
            s.onload = function () { log.push('load', this === s); };
            s.onerror = function () { log.push('error'); };
            </script>
            """
        try await open(body: body, files: ["/x.js": "log.push('ran')"]) { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("log.length >= 3") == true }))
            #expect(tab.rootFrame.js.evaluate("log.join('|')") == "ran|load|true")
        }
    }

    @Test func aMissingScriptFiresErrorAndNotLoad() async throws {
        let body: String = """
            <div id="box"></div><script>
            var log = [];
            var s = document.createElement('script');
            s.onload = function () { log.push('load'); };
            s.addEventListener('error', function (e) { log.push(e.type); });
            s.src = '/missing.js';
            document.getElementById('box').appendChild(s);
            </script>
            """
        try await open(body: body) { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("log.length > 0") == true }))
            #expect(tab.rootFrame.js.evaluate("log.join('|')") == "error")
        }
    }

    @Test func scriptsInTheMarkupFireTheirEventsAndDoNotBubble() async throws {
        let body: String = """
            <script src="/start.js" onload="log.push('start')" onerror="log.push('bad')"></script>
            <script src="/missing.js" onload="log.push('bad')" onerror="log.push('missing')"></script>
            """
        try await open(body: body, files: ["/start.js": "var log = []; var bubbled = 0"], bodyAttributes: "onload='bubbled += 1' onerror='bubbled += 1'") { tab in
            #expect(tab.rootFrame.js.evaluate("log.join('|') + '|' + bubbled") == "start|missing|0")
        }
    }

    @Test func aScriptThatThrowsStillFiresLoad() async throws {
        let body: String = """
            <script>var loads = 0;
            var s = document.createElement('script');
            s.onload = function () { loads += 1; };
            s.src = '/throws.js';
            document.documentElement.appendChild(s);
            </script>
            """
        try await open(body: body, files: ["/throws.js": "throw new Error('no')"]) { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("loads") == 1 }))
        }
    }

    @Test func theNextPageRunsAScriptThePreviousPageAlreadyRan() async throws {
        let body: String = """
            <script>
            var s = document.createElement('script');
            s.src = '/x.js';
            document.documentElement.appendChild(s);
            </script>
            """
        let site: ScriptedSite = ScriptedSite(files: [
            "/": "<html><body>\(body)</body></html>", "/next": "<html><head><title>next</title></head><body>\(body)</body></html>",
            "/x.js": "window.ran = true",
        ])
        try await site.open { tab in
            tab.load(WebURL("https://\(site.url.host)/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("location.href.slice(-5) + (window.ran === true)") == "/nexttrue" }))
        }
    }

    private func open(
        body: String, files: [String: String] = [:], bodyAttributes: String = "", _ check: (BrowserTab) async throws -> Void
    ) async throws {
        var all: [String: String] = files
        all["/"] = "<html><head></head><body \(bodyAttributes)>\(body)</body></html>"
        try await ScriptedSite(files: all).open(check)
    }
}
