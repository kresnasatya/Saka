import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WorkerFetchTests {
    @Test func aWorkerReadsTextAndBytes() async throws {
        try await open(.bytes(Data([0, 255, 65]), type: "a/b")) { tab, server in
            #expect(await result(tab, "fetch(self.origin + '/w/a').then(function (r) { return r.arrayBuffer().then(function (b) { return r.status + r.type + new Uint8Array(b).join(); }); })") == "200basic0,255,65")
            #expect(server.heads.last?.lowercased().contains("referer:") == false)
        }
    }

    @Test func aWorkerCanUseXMLHttpRequest() async throws {
        try await open(.page("hello")) { tab, _ in
            #expect(await result(tab, "new Promise(function (done) { var r = new XMLHttpRequest(); r.open('GET', self.origin + '/w/b'); r.onload = function () { done(r.responseText); }; r.send(); })") == "hello")
            #expect(await result(tab, "new Promise(function (done) { var r = new XMLHttpRequest(); r.open('GET', self.origin + '/w/b', false); r.send(); done(r.responseText); })") == "hello")
        }
    }

    @Test(arguments: [(nil, "TypeError"), ("*", "corssecret")] as [(String?, String)])
    func anotherOriginDecidesWhatAWorkerReads(allowed: String?, expected: String) async throws {
        try await open(.page("")) { tab, _ in
            let other: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: allowed.map({ ["Access-Control-Allow-Origin": $0] }) ?? [:], body: "secret"))
            defer { other.stop() }
            let address: String = try await other.start()
            #expect(await result(tab, "fetch('\(address)').then(function (r) { return r.text().then(function (t) { return r.type + t; }); }, function (e) { return e.name; })") == expected)
        }
    }

    @Test func thePolicyOfThePageCountsInABlobWorker() async throws {
        try await open(.page(""), policy: "connect-src 'none'") { tab, server in
            let before: Int = server.requests.count
            #expect(await result(tab, "fetch(self.origin + '/w/c').catch(function (e) { return e.name; })") == "TypeError")
            #expect(server.requests.count == before)
        }
    }

    @Test(arguments: ["fetch('/relative')", "fetch(self.origin + '/w/d')"])
    func aFailedRequestIsATypeError(code: String) async throws {
        try await open(.hangUp) { tab, _ in
            #expect(await result(tab, "\(code).catch(function (e) { return e.name; })") == "TypeError")
        }
    }

    @Test func aWorkerCanStopARequest() async throws {
        try await open(.silence) { tab, _ in
            #expect(await result(tab, "(function () { var c = new AbortController(); setTimeout(function () { c.abort('why'); }, 20); return fetch(self.origin + '/w/e', { signal: c.signal }).catch(String); })()") == "why")
        }
    }

    @Test func aTerminatedWorkerGetsNoAnswer() async throws {
        try await open(.silence) { tab, server in
            let before: Int = server.requests.count
            run(tab, "var got = 'nothing', w = make(\"fetch(self.origin + '/w/f').then(function () { postMessage('answer'); }, function () { postMessage('failure'); });\"); w.onmessage = function (e) { got = e.data; };")
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            run(tab, "w.terminate()")
            try await Task.sleep(nanoseconds: 100_000_000)
            #expect(tab.rootFrame.js.evaluate("got") == "nothing")
        }
    }

    // MARK: - Helpers

    private func run(_ tab: BrowserTab, _ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    private func result(_ tab: BrowserTab, _ code: String) async -> String? {
        run(tab, """
            var ended, worker = make(`Promise.resolve().then(function () { return \(code); }).then(function (v) { postMessage(String(v)); }, function (e) { postMessage('failed ' + e); });`);
            worker.onmessage = function (e) { ended = e.data; worker.terminate(); };
        """)
        _ = await ScriptedSite.wait({ tab.rootFrame.js.evaluate("ended !== undefined") == true })
        return tab.rootFrame.js.evaluate("ended")
    }

    private func open(_ reply: LocalPageServer.Reply, policy: String? = nil, _ check: (BrowserTab, LocalPageServer) async throws -> Void) async throws {
        let headers: [String: String] = policy.map({ ["Content-Security-Policy": $0] }) ?? [:]
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: headers.merging(["Content-Type": "text/html"], uniquingKeysWith: { $1 }), body: "<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            run(tab, "function make(code) { return new Worker(URL.createObjectURL(new Blob([code]))); }")
            server.setReply(reply)
            try await check(tab, server)
        }
    }
}
