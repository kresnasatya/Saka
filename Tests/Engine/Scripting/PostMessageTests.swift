import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PostMessageTests {
    private static let listen: String = """
        var log = [], last = null;
        addEventListener('message', function (event) { last = event; log.push(event.data); });
        """

    // MARK: - Delivery

    @Test(arguments: IframePage.Child.allCases)
    func aMessageSaysWhoSentItAndCanBeAnswered(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            page.outer.run(script: "test", code: Self.listen)
            page.inner.run(script: "test", code: Self.listen + "onmessage = function (event) { event.source.postMessage({ back: event.data.n + 1 }, event.origin); }")
            page.outer.run(script: "test", code: "w.postMessage({ n: 7 }, '*')")
            try #require(await ScriptedSite.wait({ page.outer.evaluate("log.length === 1") == true }))

            let outerOrigin: String = "https://" + page.tab.url.host
            let innerOrigin: String = child == .sameOrigin ? outerOrigin : "https://other-site.example"
            #expect(page.outer.evaluate("""
                [log[0].back, last.origin, last.source === w, last.isTrusted, last.target === window, last.lastEventId, last.ports.length].join()
            """) == "8,\(innerOrigin),true,true,true,,0")
            #expect(page.inner.evaluate("[log[0].n, last.origin, last.source === parent].join()") == "7,\(outerOrigin),true")
        }
    }

    @Test func aMessageArrivesInALaterTaskAndInOrder() async throws {
        try await open { js in
            js.run(script: "test", code: Self.listen + "postMessage(1); postMessage(2, '/'); postMessage(3, { targetOrigin: '*' }); var during = log.length;")
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 3") == true }))
            #expect(js.evaluate("during + '|' + log.join() + '|' + (last.source === window)") == "0|1,2,3|true")
        }
    }

    @Test func theMessageIsCopiedWhenItIsSent() async throws {
        try await open { js in
            js.run(script: "test", code: Self.listen + "var sent = { n: 1 }; postMessage(sent); sent.n = 2;")
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 1") == true }))
            #expect(js.evaluate("log[0].n + String(log[0] !== sent)") == "1true")
        }
    }

    // MARK: - Who may read it

    @Test(arguments: [
        ("'*'", true), ("'https://other-site.example'", true), ("'https://other-site.example/some/path?q'", true), ("'https://OTHER-site.example:443'", true),
        ("'http://other-site.example'", false), ("'https://other-site.example:444'", false), ("'https://example.com'", false), ("'/'", false),
        ("undefined", false),
    ])
    func onlyTheNamedOriginGetsTheMessage(target: String, arrives: Bool) async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.inner.run(script: "test", code: Self.listen)
            page.outer.run(script: "test", code: "w.postMessage('first', \(target)); w.postMessage('last', '*')")
            try #require(await ScriptedSite.wait({ page.inner.evaluate("log.indexOf('last') !== -1") == true }))
            #expect(page.inner.evaluate("log.join()") == (arrives ? "first,last" : "last"))
        }
    }

    @Test(arguments: [("'example.com'", "SyntaxError"), ("'null'", "SyntaxError"), ("''", "SyntaxError"), ("'*'", "none")])
    func aTargetThatIsNotAnAddressIsRefused(target: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate(IframePage.errorName + "; nameOf(function () { postMessage(1, \(target)); })") == expected)
        }
    }

    @Test func aSandboxedFrameSendsNullAsItsOrigin() async throws {
        try await IframePage.open(.sameOrigin, attributes: "sandbox") { page in
            page.outer.run(script: "test", code: Self.listen)
            page.inner.run(script: "test", code: "parent.postMessage('x', '*')")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("log.length === 1") == true }))
            #expect(page.outer.evaluate("last.origin") == "null")
        }
    }

    // MARK: - Too late

    @Test func aMessageForThePreviousPageIsNotGivenToTheNextOne() async throws {
        let next: String = "<html><body><script>\(Self.listen)</script></body></html>"
        try await IframePage.open(.otherOrigin, files: ["/next": next]) { page in
            let old: JSRuntime = page.inner
            page.outer.run(script: "test", code: "w.location = 'https://other-site.example/next'")
            try #require(await ScriptedSite.wait({ page.inner !== old && !page.tab.isLoading }))
            old.run(script: "test", code: "postMessage('old', '*')")
            page.outer.run(script: "test", code: "w.postMessage('new', '*')")
            try #require(await ScriptedSite.wait({ page.inner.evaluate("log.length > 0") == true }))
            #expect(page.inner.evaluate("log.join()") == "new")
        }
    }

    @Test func aMessageToAFrameRemovedMeanwhileIsDropped() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.inner.run(script: "test", code: "var up = parent; onmessage = function () { up.arrived = true; }")
            page.outer.run(script: "test", code: Self.listen + "w.postMessage('x', '*'); f.remove(); postMessage('after', '*')")
            try #require(await ScriptedSite.wait({ page.outer.evaluate("log.length === 1") == true }))
            #expect(page.outer.evaluate("typeof arrived") == "undefined")
        }
    }

    // MARK: - Helpers

    private func open(_ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in try await check(tab.rootFrame.js) }
    }
}
