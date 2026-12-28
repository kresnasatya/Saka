import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FetchTests {
    // MARK: - The answer

    @Test func theAnswerHasItsStatusHeadersAndText() async throws {
        try await open(.answer(status: 201, headers: ["X-One": "1", "Set-Cookie": "f=1", "Content-Type": "text/plain"], body: "hello")) { tab, _, _ in
            #expect(await result(tab, """
                fetch('/f/a#part').then(function (r) { return r.text().then(function (t) {
                  return [r.status, r.ok, r.type, r.url === location.origin + '/f/a', r.redirected, r.headers.get('x-one'), r.headers.get('set-cookie'), t].join(); }); })
            """) == "201,true,basic,true,false,1,,hello")
        }
    }

    @Test func bytesArriveUnchanged() async throws {
        try await open(.bytes(Data([0, 255, 254, 128, 65]), type: "a/b")) { tab, _, _ in
            #expect(await result(tab, "fetch('/f/b').then(function (r) { return r.arrayBuffer(); }).then(function (b) { return new Uint8Array(b).join(); })") == "0,255,254,128,65")
            #expect(await result(tab, "fetch('/f/b').then(function (r) { return r.blob(); }).then(function (b) { return b.size + b.type; })") == "5a/b")
        }
    }

    @Test func textThatIsNotUTF8IsStillShown() async throws {
        try await open(.bytes(Data([65, 255, 66]), type: "text/plain")) { tab, _, _ in
            #expect(await result(tab, "fetch('/f/t').then(function (r) { return r.text(); })") == "A\u{fffd}B")
            #expect(tab.rootFrame.js.evaluate("var x = new XMLHttpRequest(); x.open('GET', '/f/t', false); x.send(); x.responseText") == "A\u{fffd}B")
        }
    }

    @Test(arguments: ["new Headers()", "new Request('/a')", "new Response()"])
    func theObjectsCannotBeCopiedToAnotherPage(code: String) async throws {
        try await open(.page("")) { tab, _, _ in
            #expect(tab.rootFrame.js.evaluate("var name = 'none'; try { structuredClone(\(code)); } catch (error) { name = error.name; } name") == "DataCloneError")
        }
    }

    @Test func anErrorStatusIsNotAFailure() async throws {
        try await open(.answer(status: 404, headers: [:], body: "gone")) { tab, _, _ in
            #expect(await result(tab, "fetch('/f/c').then(function (r) { return r.status + '' + r.ok; })") == "404false")
        }
    }

    @Test func anAnswerWithoutABodyHasNone() async throws {
        try await open(.answer(status: 204, headers: [:], body: "")) { tab, _, _ in
            #expect(await result(tab, "fetch('/f/d').then(function (r) { return r.status + String(r.body); })") == "204null")
            #expect(await result(tab, "fetch('/f/d', { method: 'HEAD' }).then(function (r) { return String(r.body); })") == "null")
        }
    }

    @Test(arguments: ["fetch('/f/e')", "fetch('https://')", "fetch('/f/e', { method: 'TRACE' })", "fetch()", "fetch('about:blank')", "fetch('ftp://a.example/')"])
    func whatCannotBeFetchedIsATypeError(code: String) async throws {
        try await open(.hangUp) { tab, _, _ in
            #expect(await result(tab, "\(code).catch(function (e) { return e.name; })") == "TypeError")
        }
    }

    // MARK: - The request

    @Test func methodHeadersAndBodyReachTheServer() async throws {
        try await open(.page("")) { tab, server, _ in
            _ = await result(tab, "fetch(new Request('/f/g', { method: 'put', headers: { 'X-Own': '1', Cookie: 'stolen=1' }, body: new Uint8Array([99, 97, 102, 195, 169]) }))")
            #expect(server.requests.last == LocalPageServer.Request(method: "PUT", body: "caf\u{e9}"))
            let head: String = try #require(server.heads.last).lowercased()
            #expect(head.hasPrefix("put /f/g http/1.1") && head.contains("x-own: 1\r\n") && head.contains("origin: http://127.0.0.1") && !head.contains("stolen"))
        }
    }

    @Test func aStreamIsSentWhenItIsComplete() async throws {
        try await open(.page("")) { tab, server, _ in
            _ = await result(tab, """
                fetch('/f/h', { method: 'POST', duplex: 'half', body: new ReadableStream({ start: function (c) { setTimeout(function () { c.enqueue(new Uint8Array([65, 66])); c.close(); }, 5); } }) })
            """)
            #expect(server.requests.last == LocalPageServer.Request(method: "POST", body: "AB"))
        }
    }

    @Test func aRequestIsUsedUp() async throws {
        try await open(.page("")) { tab, _, _ in
            #expect(await result(tab, "var r = new Request('/f/i', { method: 'POST', body: 'x' }); fetch(r); var used = r.bodyUsed; fetch(r).catch(function (e) { return used + e.name; })") == "trueTypeError")
        }
    }

    @Test(arguments: [("", "PAGE/page"), ("referrerPolicy: 'no-referrer'", nil), ("referrerPolicy: 'origin'", "PAGE/"), ("referrer: ''", nil), ("referrer: '/other'", "PAGE/other")] as [(String, String?)])
    func theReferrerCanBeChosen(options: String, expected: String?) async throws {
        try await open(.page("")) { tab, server, page in
            _ = await result(tab, "fetch('/f/j', { \(options) })")
            let line: Substring? = try #require(server.heads.last).split(separator: "\r\n").first(where: { $0.lowercased().hasPrefix("referer: ") })
            #expect(line.map({ String($0.dropFirst(9)) }) == expected?.replacingOccurrences(of: "PAGE", with: page))
        }
    }

    // MARK: - Stopping

    @Test func abortStopsTheRequest() async throws {
        try await open(.silence) { tab, server, _ in
            let before: Int = server.requests.count
            run(tab, "var c = new AbortController(), got; fetch('/f/k', { signal: c.signal }).then(String, function (e) { got = e.name + (e === c.signal.reason); });")
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            run(tab, "c.abort()")
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("got") == "AbortErrortrue" }))
            #expect(tab.rootFrame.js.evaluate("Object.keys(__requests).length") == 0)
        }
    }

    @Test func aRequestThatWasAbortedBeforeIsNotSent() async throws {
        try await open(.page("")) { tab, server, _ in
            let before: Int = server.requests.count
            #expect(await result(tab, "fetch('/f/l', { signal: AbortSignal.abort('why') }).catch(String)") == "why")
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(server.requests.count == before)
        }
    }

    @Test func abortWhileTheBodyIsReadSendsNothing() async throws {
        try await open(.page("")) { tab, server, _ in
            let before: Int = server.requests.count
            #expect(await result(tab, "var c = new AbortController(); setTimeout(function () { c.abort('why'); }, 5); fetch('/f/s', { method: 'POST', duplex: 'half', signal: c.signal, body: new ReadableStream() }).catch(String)") == "why")
            #expect(server.requests.count == before)
        }
    }

    @Test func abortAfterTheAnswerDoesNothing() async throws {
        try await open(.page("late")) { tab, _, _ in
            #expect(await result(tab, "var c = new AbortController(); fetch('/f/m', { signal: c.signal }).then(function (r) { c.abort(); return r.text(); })") == "late")
        }
    }

    @Test func anAnswerForThePreviousPageIsDropped() async throws {
        try await open(.silence) { tab, server, _ in
            let old: JSRuntime = tab.rootFrame.js
            let before: Int = server.requests.count
            run(tab, "var got = 'nothing'; fetch('/f/n').then(function () { got = 'answer'; }, function () { got = 'failure'; });")
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            server.setReply(.page("<p>next</p>"))
            tab.load(tab.url.resolve("/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(old.evaluate("got") == "nothing")
        }
    }

    // MARK: - Redirects

    @Test(arguments: [("follow", "200,true,landed,basic"), ("error", "TypeError"), ("manual", "0,false,,opaqueredirect")])
    func redirectsFollowTheMode(mode: String, expected: String) async throws {
        try await open(.page("landed")) { tab, _, _ in
            #expect(await result(tab, "fetch('/hop/start', { redirect: '\(mode)' }).then(function (r) { return r.text().then(function (t) { return [r.status, r.redirected, t, r.type].join(); }); }, function (e) { return e.name; })") == expected)
        }
    }

    // MARK: - Other origins

    @Test(arguments: [
        ("{}", nil, "TypeError"), ("{}", "*", "cors,200,secret"), ("{ mode: 'same-origin' }", "*", "TypeError"), ("{ mode: 'no-cors' }", nil, "opaque,0,"), ("{ credentials: 'include' }", "*", "TypeError"),
    ] as [(String, String?, String)])
    func anotherOriginDecidesWhoReads(options: String, allowed: String?, expected: String) async throws {
        try await open(.page("")) { tab, _, _ in
            let other: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: allowed.map({ ["Access-Control-Allow-Origin": $0] }) ?? [:], body: "secret"))
            defer { other.stop() }
            let address: String = try await other.start()
            #expect(await result(tab, "fetch('\(address)', \(options)).then(function (r) { return r.text().then(function (t) { return [r.type, r.status, t].join(); }); }, function (e) { return e.name; })") == expected)
        }
    }

    @Test func withoutPermissionOnlyPlainRequestsAreSent() async throws {
        try await open(.page("")) { tab, _, _ in
            let other: LocalPageServer = try LocalPageServer(reply: .page(""))
            defer { other.stop() }
            let address: String = try await other.start()
            #expect(await result(tab, "fetch('\(address)', { method: 'DELETE' }).catch(function (e) { return e.name; })") == "TypeError")
            #expect(other.requests.map(\.method) == ["OPTIONS"])
            _ = await result(tab, "fetch('\(address)', { mode: 'no-cors', method: 'POST', headers: { 'X-Own': '1' }, body: 'x' })")
            #expect(other.requests.map(\.method) == ["OPTIONS", "POST"])
            #expect(other.heads.last?.lowercased().contains("x-own") == false)
        }
    }

    @Test func cookiesFollowTheCredentialsMode() async throws {
        try await open(.answer(status: 200, headers: ["Set-Cookie": "fetched=1; Path=/f"], body: "")) { tab, server, _ in
            for mode: String in ["omit", "same-origin", "omit", "include"] { _ = await result(tab, "fetch('/f/o', { credentials: '\(mode)' })") }
            #expect(server.cookies.suffix(4).map({ $0?.contains("fetched=1") ?? false }) == [false, false, false, true])
        }
    }

    // MARK: - Addresses without a server

    @Test func dataAndBlobAddressesAreRead() async throws {
        try await open(.page("")) { tab, _, _ in
            #expect(await result(tab, "fetch('data:a/b;base64,AP8=').then(function (r) { return r.bytes().then(function (b) { return [r.status, r.type, r.headers.get('content-type'), b.join('+')].join(); }); })") == "200,basic,a/b,0+255")
            #expect(await result(tab, "fetch(URL.createObjectURL(new Blob([new Uint8Array([0, 255])], { type: 'c/d' }))).then(function (r) { return r.blob(); }).then(function (b) { return b.size + b.type; })") == "2c/d")
        }
    }

    // MARK: - Content security

    @Test func thePolicyCanForbidARequest() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: ["Content-Security-Policy": "connect-src 'none'", "Content-Type": "text/html"], body: "<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            let before: Int = server.requests.count
            #expect(await result(tab, "fetch('/f/r').catch(function (e) { return e.name; })") == "TypeError")
            #expect(server.requests.count == before)
        }
    }

    // MARK: - Integrity and timing

    @Test(arguments: [("sha256-LPJNul+wow4m6DsqxbninhsWHlwfp0JecwQzYpOLmCQ=", "hello"), ("sha256-AAAA", "TypeError")])
    func aWrongHashIsAFailure(integrity: String, expected: String) async throws {
        try await open(.page("hello")) { tab, _, _ in
            #expect(await result(tab, "fetch('/f/p', { integrity: '\(integrity)' }).then(function (r) { return r.text(); }, function (e) { return e.name; })") == expected)
        }
    }

    @Test func theRequestIsInTheTimeline() async throws {
        try await open(.page("four")) { tab, _, _ in
            #expect(await result(tab, """
                fetch('/f/q').then(function () { return performance.getEntriesByType('resource').filter(function (e) { return /\\/f\\/q$/.test(e.name); }).map(function (e) { return e.initiatorType + e.decodedBodySize; }).join(); })
            """) == "fetch4")
        }
    }

    // MARK: - Helpers

    private func run(_ tab: BrowserTab, _ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    private func result(_ tab: BrowserTab, _ code: String) async -> String? {
        let parts: (before: String, last: String) = split(code)
        run(tab, "\(parts.before) var ended; (\(parts.last)).then(function (v) { ended = String(v); }, function (e) { ended = 'failed ' + e; });")
        _ = await ScriptedSite.wait({ tab.rootFrame.js.evaluate("ended !== undefined") == true })
        return tab.rootFrame.js.evaluate("var was = ended; ended = undefined; was")
    }

    private func split(_ code: String) -> (before: String, last: String) {
        guard code.hasPrefix("var "), let start: Range<String.Index> = code.range(of: "; fetch(", options: code.contains("used = ") ? .backwards : []) else { return ("", code) }
        return (String(code[..<code.index(after: start.lowerBound)]), String(code[code.index(start.lowerBound, offsetBy: 2)...]))
    }

    private func open(_ reply: LocalPageServer.Reply, _ check: (BrowserTab, LocalPageServer, String) async throws -> Void) async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            server.setReply(reply)
            try await check(tab, server, "http://127.0.0.1:\(tab.url.port)")
        }
    }
}
