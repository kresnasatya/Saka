import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MetaPolicyTests {
    // MARK: - After the tag

    @Test func theTagAppliesToEverythingBelowIt() async throws {
        let page: String = Self.page(head: Self.tag("default-src 'none'; script-src 'self'"), body: """
            <script>window.inline = true</script><script src="/x.js"></script>
            <p id="p" onclick="window.clicked = true">x</p>
            """)
        try await open(page) { tab in
            #expect(Self.seen("window.inline", in: tab) == false)
            #expect(Self.seen("window.external", in: tab) == true)
            tab.rootFrame.js.run(script: "test", code: """
                document.getElementById('p').dispatchEvent(new Event('click'));
                var evalError = '', handle = setTimeout('window.timer = true', 1);
                try { eval('1'); } catch (e) { evalError = e.name; }
                var x = new XMLHttpRequest();
                x.open('GET', '/data.txt', false);
                x.send();
            """)
            #expect(Self.seen("window.clicked", in: tab) == false)
            #expect(tab.rootFrame.js.evaluate("[evalError, handle, x.responseText].join('|')") == "EvalError|0|")
        }
    }

    @Test func aBlockedFileGetsAnErrorEvent() async throws {
        let page: String = Self.page(
            head: #"<script src="/listen.js"></script>"# + Self.tag("script-src 'nonce-good'"), body: #"<script id="s" src="/x.js"></script>"#
        )
        try await open(page) { tab in
            #expect(Self.seen("window.external", in: tab) == false)
            #expect(Self.seen("window.failed", in: tab) == true)
        }
    }

    // MARK: - Before the tag

    @Test func scriptsAboveTheTagStillRun() async throws {
        let page: String = Self.page(
            head: #"<script>window.inline = true</script><script src="/x.js"></script>"# + Self.tag("script-src 'none'"),
            body: #"<script>window.late = true</script><script src="/y.js"></script>"#
        )
        try await open(page) { tab in
            #expect(Self.seen("window.inline", in: tab) == true)
            #expect(Self.seen("window.external", in: tab) == true)
            #expect(Self.seen("window.late", in: tab) == false)
            #expect(Self.seen("window.lateExternal", in: tab) == false)
        }
    }

    @Test func stylesheetsAboveTheTagStillApplyAfterAReload() async throws {
        let link: (String) -> String = { #"<link rel="stylesheet" href="\#($0)">"# }
        let page: String = Self.page(head: link("/a.css") + Self.tag("style-src 'none'") + link("/b.css"), body: "<p>x</p>")
        try await open(page) { tab in
            for _: Int in 0..<2 {
                tab.rootFrame.render()
                let p: ElementRef? = treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.tag == "p" })
                #expect(p?.style.computed.text.color == BrowserColor.parse("blue"))
                tab.rootFrame.reloadStylesheets()
            }
        }
    }

    @Test func aScriptAboveTheTagMayDoWhatThePolicyForbidsLater() async throws {
        let page: String = Self.page(head: """
            <script>
            window.evaluated = eval('1 + 1') + new Function('return 3')();
            window.handle = setTimeout('window.timer = true', 1);
            var added = document.createElement('script');
            added.src = '/x.js';
            document.documentElement.appendChild(added);
            var x = new XMLHttpRequest();
            x.open('GET', '/data.txt', false);
            x.send();
            window.data = x.responseText;
            setTimeout(function () { try { eval('1'); window.later = 'ran'; } catch (e) { window.later = e.name; } }, 1);
            </script>
            """ + Self.tag("default-src 'none'"), body: #"<script src="/y.js"></script>"#)
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("[evaluated, handle > 0, data].join('|')") == "5|true|body")
            #expect(Self.seen("window.external", in: tab) == true)
            #expect(await ScriptedSite.wait({ Self.seen("window.timer", in: tab) && Self.seen("window.later", in: tab) }))
            #expect(tab.rootFrame.js.evaluate("later") == "EvalError")
        }
    }

    @Test func aHandlerAboveTheTagWorksUntilItIsChanged() async throws {
        let page: String = "<!DOCTYPE html><html onclick=\"window.clicks = (window.clicks || 0) + 1\"><head>"
            + Self.tag("script-src 'self'") + "</head><body><p>x</p></body></html>"
        try await open(page) { tab in
            tab.rootFrame.js.run(script: "click", code: "document.documentElement.dispatchEvent(new Event('click'))")
            #expect(tab.rootFrame.js.evaluate("window.clicks") == 1)
            tab.rootFrame.js.run(script: "click", code: """
                document.documentElement.setAttribute('onclick', 'window.clicks = 100');
                document.documentElement.dispatchEvent(new Event('click'));
            """)
            #expect(tab.rootFrame.js.evaluate("window.clicks") == 1)
        }
    }

    // MARK: - Several policies

    @Test(arguments: [
        ("script-src 'self'", "script-src 'unsafe-inline'", false), ("script-src 'unsafe-inline'", "script-src 'self'", false),
        ("script-src 'unsafe-inline'", "script-src 'unsafe-inline'", true), ("script-src 'self'", "img-src *", false),
    ])
    func theHeaderAndTheTagBothCount(header: String, tag: String, runs: Bool) async throws {
        let page: String = Self.page(head: Self.tag(tag), body: "<script>window.inline = true</script>")
        try await open(page, header: header) { tab in
            #expect(Self.seen("window.inline", in: tab) == runs)
        }
    }

    @Test func theHeaderStillAppliesAboveTheTag() async throws {
        let page: String = Self.page(head: "<script>window.inline = true</script>" + Self.tag("img-src *"), body: "")
        try await open(page, header: "script-src 'self'") { tab in
            #expect(Self.seen("window.inline", in: tab) == false)
        }
    }

    @Test func eachTagAddsToTheOnesAboveIt() async throws {
        let script: (String) -> String = { #"<script nonce="\#($0)">window.\#($0) = (window.\#($0) || 0) + 1</script>"# }
        let page: String = Self.page(
            head: Self.tag("script-src 'nonce-a' 'nonce-b'") + script("a") + script("b") + script("c")
                + Self.tag("script-src 'nonce-a'") + script("a") + script("b"),
            body: ""
        )
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("[window.a, window.b, window.c === undefined].join('|')") == "2|1|true")
        }
    }

    @Test func aCommaDoesNotStartAnotherPolicy() async throws {
        let page: String = Self.page(head: Self.tag("script-src 'unsafe-inline' a.com, connect-src 'none'"), body: """
            <script>var x = new XMLHttpRequest(); x.open('GET', '/data.txt', false); x.send(); window.data = x.responseText;</script>
            """)
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("window.data") == "body")
        }
    }

    // MARK: - Which tags count

    @Test(arguments: [
        #"<meta http-equiv="CONTENT-security-policy" content="script-src 'self'">"#,
        #"<meta content="script-src &#39;self&#39;" http-equiv="Content-Security-Policy">"#,
    ])
    func acceptedSpellings(tag: String) async throws {
        try await open(Self.page(head: tag, body: "<script>window.inline = true</script>")) { tab in
            #expect(Self.seen("window.inline", in: tab) == false)
        }
    }

    @Test(arguments: [
        (#"<meta http-equiv="Content-Security-Policy" content="">"#, ""),
        (#"<meta http-equiv="Content-Security-Policy">"#, ""),
        (#"<meta http-equiv="Content-Security-Policy" content=" ; ">"#, ""),
        (#"<meta http-equiv="Content-Security-Policy-Report-Only" content="script-src 'none'">"#, ""),
        (#"<meta name="Content-Security-Policy" content="script-src 'none'">"#, ""),
        ("", #"<div><meta http-equiv="Content-Security-Policy" content="script-src 'none'"></div>"#),
    ])
    func ignoredTags(head: String, body: String) async throws {
        try await open(Self.page(head: head, body: body + "<script>window.inline = eval('true')</script>")) { tab in
            #expect(Self.seen("window.inline", in: tab) == true)
        }
    }

    @Test func thePolicyDoesNotFollowToTheNextPage() async throws {
        try await open(Self.page(head: Self.tag("script-src 'none'"), body: "")) { tab in
            tab.load(WebURL("https://" + tab.url.host + "/next"))
            #expect(await ScriptedSite.wait({ Self.seen("window.inline", in: tab) }))
        }
    }

    // MARK: - Helpers

    private static func seen(_ name: String, in tab: BrowserTab) -> Bool {
        return tab.rootFrame.js.evaluate("\(name) !== undefined") == true
    }

    private static func tag(_ policy: String) -> String {
        return #"<meta http-equiv="Content-Security-Policy" content="\#(policy)">"#
    }

    private static func page(head: String, body: String) -> String {
        return "<!DOCTYPE html><html><head>\(head)</head><body>\(body)</body></html>"
    }

    private func open(_ page: String, header: String? = nil, _ check: (BrowserTab) async throws -> Void) async throws {
        let files: [String: String] = [
            "/": page, "/x.js": "window.external = true", "/y.js": "window.lateExternal = true", "/data.txt": "body",
            "/listen.js": "document.getElementById('s').addEventListener('error', function () { window.failed = true; })",
            "/a.css": "p { color: blue }", "/b.css": "p { color: red }",
            "/next": "<html><body><script>window.inline = true</script></body></html>",
        ]
        let headers: [String: String] = header.map({ ["content-security-policy": $0] }) ?? [:]
        try await ScriptedSite(files: files, pageHeaders: headers).open(check)
    }
}
