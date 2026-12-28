import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct HistoryReplaceStateTests {
    @Test(arguments: [
        ("'/new?a=1#b'", "/new?a=1#b"), ("'?a=1'", "/dir/page?a=1"), ("'#b'", "/dir/page#b"), ("'other'", "/dir/other"),
        ("''", "/dir/page"), ("null", "/dir/page"), ("undefined", "/dir/page"),
    ])
    func changesTheAddressWithoutLoading(argument: String, expected: String) async throws {
        try await open { tab, origin in
            tab.rootFrame.js.run(script: "replace", code: "window.kept = true; history.replaceState({ n: 7 }, '', \(argument))")

            #expect(tab.url.toString() == origin + expected)
            #expect(tab.rootFrame.js.evaluate("location.href") == origin + expected)
            #expect(tab.rootFrame.js.evaluate("[history.state.n, kept].join('|')") == "7|true")
            #expect(!tab.canGoBack)
        }
    }

    @Test(arguments: [
        "'https://other.example/dir/page'", "'http://' + location.host + '/dir/page'", "'https://' + location.host + ':8443/'",
        "'mailto:me@example.com'", "'https://user:pw@' + location.host + '/'",
    ])
    func refusesAnAddressOnAnotherOrigin(argument: String) async throws {
        try await open { tab, origin in
            #expect(tab.rootFrame.js.evaluate("""
                var name = 'none';
                try { history.replaceState(1, '', \(argument)); } catch (e) { name = e.name; }
                [name, history.state === null].join('|')
            """) == "SecurityError|true")
            #expect(tab.url.toString() == origin + "/dir/page")
        }
    }

    @Test func goingBackReturnsToTheReplacedAddress() async throws {
        try await open { tab, origin in
            tab.rootFrame.js.run(script: "replace", code: "history.replaceState(null, '', '/new')")
            tab.load(WebURL(origin + "/second"))
            #expect(await ScriptedSite.wait({ tab.url.toString() == origin + "/second" }))

            tab.goBack()

            #expect(await ScriptedSite.wait({ tab.url.toString() == origin + "/new" }))
        }
    }

    @Test func aRelativeStylesheetSurvivesTheNewAddress() async throws {
        try await open { tab, _ in
            tab.rootFrame.js.run(script: "replace", code: """
                history.replaceState(null, '', '/elsewhere/page');
                var style = document.createElement('style');
                style.textContent = 'div { color: red }';
                document.documentElement.appendChild(style);
            """)
            tab.rootFrame.render()

            let p: ElementRef? = treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.tag == "p" })
            #expect(p?.style.computed.text.color == BrowserColor.parse("blue"))
        }
    }

    private func open(_ check: (BrowserTab, String) async throws -> Void) async throws {
        let page: String = #"<html><head><link rel="stylesheet" href="a.css"></head><body><p>x</p></body></html>"#
        let site: ScriptedSite = ScriptedSite(path: "/dir/page", files: [
            "/dir/page": page, "/dir/a.css": "p { color: blue }", "/new": page, "/second": page,
        ])
        try await site.open { tab in try await check(tab, "https://" + site.url.host) }
    }
}
