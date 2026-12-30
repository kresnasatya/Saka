import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct XMLHttpRequestTests {
    private static let setUp: String = """
        var log = [];
        function watched() {
          var x = new XMLHttpRequest();
          x.addEventListener('readystatechange', function () { log.push(x.readyState); });
          ['loadstart', 'progress', 'load', 'error', 'abort', 'timeout', 'loadend'].forEach(function (type) {
            x.addEventListener(type, function (event) { log.push(type + (event.target === x && this === x ? '' : '!')); });
          });
          return x;
        }
        function nameOf(call) { try { call(); return 'none'; } catch (e) { return e.name; } }

        """

    // MARK: - A finished request

    @Test func aRequestDoesNotStopTheScriptAndReportsEveryStep() async throws {
        try await open(reply: .answer(status: 201, headers: ["X-One": "1", "Set-Cookie": "xhr=1"], body: "hello")) { tab, _ in
            run(tab, """
                var x = watched();
                x.open('POST', '/xhr/a#part', true);
                x.send('body');
                log.push('sent');
            """)
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("log.join()") == "1,loadstart,sent,2,3,progress,4,load,loadend")
            #expect(tab.rootFrame.js.evaluate("[x.status, x.responseText, x.response, x.getResponseHeader('x-ONE')].join()") == "201,hello,hello,1")
            #expect(tab.rootFrame.js.evaluate("""
                [x.getResponseHeader('missing') === null, x.getResponseHeader('set-cookie') === null,
                 x.getAllResponseHeaders().indexOf('x-one: 1\\r\\n') !== -1, x.responseURL === location.origin + '/xhr/a'].join()
            """) == "true,true,true,true")
        }
    }

    @Test func leavingOutTheThirdArgumentMeansAsync() async throws {
        try await open(reply: .page("late")) { tab, _ in
            run(tab, "var x = new XMLHttpRequest(); x.open('GET', '/xhr/b'); x.send(); var early = x.responseText;")
            #expect(await wait(tab, "x.readyState === 4"))
            #expect(tab.rootFrame.js.evaluate("early + '|' + x.responseText") == "|late")
        }
    }

    @Test func anErrorStatusIsStillALoad() async throws {
        try await open(reply: .answer(status: 404, headers: [:], body: "gone")) { tab, _ in
            run(tab, "var x = watched(); x.open('GET', '/xhr/c'); x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("[log.indexOf('error'), x.status, x.responseText].join()") == "-1,404,gone")
        }
    }

    @Test func jsonIsParsedAndBadJSONIsNull() async throws {
        try await open(reply: .page(#"{"a":[1,2]}"#)) { tab, server in
            run(tab, "var x = watched(); x.open('GET', '/xhr/json'); x.responseType = 'json'; x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("[x.response.a[1], x.response === x.response, nameOf(function () { x.responseText; })].join()")
                == "2,true,InvalidStateError")

            server.setReply(.page("{broken"))
            run(tab, "log = []; x.open('GET', '/xhr/json'); x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("String(x.response)") == "null")
        }
    }

    @Test func aResponseTypeSakaCannotGiveIsIgnored() async throws {
        try await open(reply: .page("")) { tab, _ in
            #expect(tab.rootFrame.js.evaluate("""
                var x = new XMLHttpRequest(); x.open('GET', '/xhr/d');
                x.responseType = 'arraybuffer'; var first = x.responseType; x.responseType = 'text'; first + '|' + x.responseType
            """) == "|text")
        }
    }

    @Test func aListenerThatThrowsDoesNotStopTheOthers() async throws {
        try await open(reply: .page("ok")) { tab, _ in
            run(tab, """
                var x = watched(), got = [];
                x.onreadystatechange = function () { throw new Error('expected by XMLHttpRequestTests'); };
                var twice = function () { got.push('function'); };
                x.addEventListener('load', twice);
                x.addEventListener('load', twice);
                x.addEventListener('load', { handleEvent: function (event) { got.push(event.type + event.loaded); } });
                var removed = function () { got.push('removed'); };
                x.addEventListener('load', removed);
                x.removeEventListener('load', removed);
                x.onload = function () { got.push('handler'); };
                x.open('GET', '/xhr/e'); x.send();
            """)
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("got.sort().join()") == "function,handler,load2")
        }
    }

    // MARK: - What is sent

    @Test func methodHeadersAndBodyReachTheServer() async throws {
        try await open(reply: .page("")) { tab, server in
            run(tab, """
                var x = watched();
                x.open('put', '/xhr/f?q=a b&list[]=\u{e9}|%zz');
                x.setRequestHeader('X-List', ' one ');
                x.setRequestHeader('x-list', 'two');
                x.setRequestHeader('Host', 'evil.example');
                x.setRequestHeader('Cookie', 'stolen=1');
                x.setRequestHeader('Sec-Fetch-Site', 'none');
                x.send('caf\u{e9}');
            """)
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(server.requests.last == LocalPageServer.Request(method: "PUT", body: "caf\u{e9}"))
            let head: String = try #require(server.heads.last).lowercased()
            #expect(head.hasPrefix("put /xhr/f?q=a%20b&list%5b%5d=%c3%a9%7c%25zz http/1.1"))
            #expect(head.contains("x-list: one, two"))
            #expect(head.contains("content-type: text/plain;charset=utf-8"))
            #expect(head.contains("origin: http://127.0.0.1:"))
            #expect(head.contains("referer: http://127.0.0.1:"))
            #expect(!head.contains("evil.example") && !head.contains("stolen"))
            #expect(head.contains("sec-fetch-site: same-origin"))
        }
    }

    @Test(arguments: [
        ("new Blob(['caf\u{e9}'], { type: 'a/b' })", "a/b"), ("new Blob(['caf\u{e9}'])", nil), ("new TextEncoder().encode('caf\u{e9}')", nil),
        ("new TextEncoder().encode('caf\u{e9}').buffer", nil),
    ] as [(String, String?)])
    func bytesAreSentAsTheyAre(body: String, type: String?) async throws {
        try await open(reply: .page("")) { tab, server in
            run(tab, "var x = watched(); x.open('POST', '/xhr/bytes'); x.send(\(body));")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(server.requests.last == LocalPageServer.Request(method: "POST", body: "caf\u{e9}"))
            let head: String = try #require(server.heads.last).lowercased()
            #expect(head.contains("content-length: 5"))
            #expect(type.map({ head.contains("content-type: \($0)\r\n") }) ?? !head.contains("content-type: text/plain"))
        }
    }

    @Test func aGetRequestHasNoBodyAndIsNeverAnsweredFromTheCache() async throws {
        try await open(reply: .page("one")) { tab, server in
            run(tab, "var x = watched(); x.open('GET', '/xhr/g'); x.send('ignored');")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(server.requests.last == LocalPageServer.Request(method: "GET", body: ""))
            server.setReply(.page("two"))
            run(tab, "log = []; x.open('GET', '/xhr/g'); x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("x.responseText") == "two")
        }
    }

    @Test func theAddressIsFixedWhenTheRequestIsOpened() async throws {
        try await open(reply: .page("")) { tab, server in
            run(tab, "var x = watched(); x.open('GET', 'here'); history.replaceState(null, '', '/other/place'); x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(server.heads.last?.hasPrefix("GET /here ") == true)
        }
    }

    // MARK: - Misuse

    @Test(arguments: [
        ("x.open('GE T', '/a')", "SyntaxError"), ("x.open('', '/a')", "SyntaxError"), ("x.open('trace', '/a')", "SecurityError"),
        ("x.open('CONNECT', '/a')", "SecurityError"), ("x.open('GET')", "TypeError"), ("x.send()", "InvalidStateError"),
        ("x.setRequestHeader('a', 'b')", "InvalidStateError"),
        ("x.open('GET', '/a'); x.setRequestHeader('a b', 'c')", "SyntaxError"),
        ("x.open('GET', '/a'); x.setRequestHeader('a', 'b\\r\\nHost: c')", "SyntaxError"),
        ("x.open('GET', '/a'); x.send(); x.send()", "InvalidStateError"),
        ("x.open('GET', '/a'); x.send(); x.setRequestHeader('a', 'b')", "InvalidStateError"),
    ])
    func refuses(code: String, expected: String) async throws {
        try await open(reply: .page("")) { tab, _ in
            #expect(tab.rootFrame.js.evaluate("var x = new XMLHttpRequest(); nameOf(function () { \(code) })") == expected)
        }
    }

    @Test func aPageCannotForgeARequestThroughTheNativeFunctions() async throws {
        try await open(reply: .page("")) { tab, server in
            let before: Int = server.requests.count
            ScriptRequestBridge(host: tab.rootFrame.js).register(on: tab.rootFrame.js.engine)
            run(tab, """
                _requestSend(99, false); _requestText(93, 'x'); _requestBytes(92, '%%%');
                _requestCancel(98);
                _requestOpen(97, 'TRACE', location.origin + '/xhr/forged'); _requestSend(97, false);
                _requestOpen(96, 'GET', 'http://a b/'); _requestSend(96, false);
                _requestOpen(95, 'GET', 'nonsense'); _requestSend(95, false);
                _requestOpen(94, 'GET', location.origin + '/xhr/real'); _requestHeader(94, 'A', 'b\\r\\nHost: evil.example'); _requestSend(94, false);
            """)
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            #expect(server.heads.last?.contains("evil.example") == false)
            #expect(!server.heads.contains(where: { $0.contains("forged") }))
        }
    }

    // MARK: - Failure

    @Test func aLostConnectionIsAnErrorEvent() async throws {
        try await open(reply: .hangUp) { tab, _ in
            run(tab, "var x = watched(); x.open('GET', '/xhr/h'); x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("log.join()") == "1,loadstart,4,error,loadend")
            #expect(tab.rootFrame.js.evaluate("[x.status, x.responseText, x.getAllResponseHeaders(), x.responseURL].join('|')") == "0|||")
        }
    }

    @Test func aSyncFailureThrows() async throws {
        try await open(reply: .hangUp) { tab, _ in
            #expect(tab.rootFrame.js.evaluate("""
                var x = new XMLHttpRequest(); x.open('GET', '/xhr/i', false); nameOf(function () { x.send(); }) + x.readyState
            """) == "NetworkError4")
        }
    }

    @Test func aSyncRequestHasItsStatusAndHeaders() async throws {
        try await open(reply: .answer(status: 202, headers: ["X-One": "1"], body: "now")) { tab, _ in
            #expect(tab.rootFrame.js.evaluate("""
                var x = watched(); x.open('GET', '/xhr/j', false); x.send();
                [x.status, x.getResponseHeader('X-One'), x.responseText].concat(log).join()
            """) == "202,1,now,1,4,load,loadend")
        }
    }

    // MARK: - Stopping early

    @Test func abortStopsTheRequestAndNothingArrivesLater() async throws {
        try await open(reply: .silence) { tab, server in
            let before: Int = server.requests.count
            run(tab, "var x = watched(); x.open('GET', '/xhr/k'); x.send();")
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            run(tab, "x.abort(); x.abort(); var state = x.readyState;")
            #expect(tab.rootFrame.js.evaluate("log.join() + '|' + state") == "1,loadstart,4,abort,loadend|0")
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(tab.rootFrame.js.evaluate("log.length") == 5)
        }
    }

    @Test func abortBeforeSendingIsQuiet() async throws {
        try await open(reply: .page("")) { tab, _ in
            #expect(tab.rootFrame.js.evaluate("var x = watched(); x.abort(); x.open('GET', '/a'); x.abort(); log.join() + '|' + x.readyState") == "1|1")
        }
    }

    @Test func abortInsideAListenerEndsTheStepsThere() async throws {
        try await open(reply: .page("ok")) { tab, _ in
            run(tab, """
                var x = watched();
                x.onreadystatechange = function () { if (x.readyState === 2) x.abort(); };
                x.open('GET', '/xhr/l'); x.send();
            """)
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(tab.rootFrame.js.evaluate("[log.indexOf('load'), log.filter(function (e) { return e === 'loadend'; }).length, x.readyState].join()")
                == "-1,1,0")
        }
    }

    @Test func openingAgainDropsTheOldAnswer() async throws {
        try await open(reply: .page("old")) { tab, server in
            run(tab, "var x = watched(); x.open('GET', '/xhr/first'); x.send(); x.open('GET', '/xhr/second');")
            try await Task.sleep(nanoseconds: 100_000_000)
            #expect(tab.rootFrame.js.evaluate("[log.indexOf('load'), x.readyState, x.responseText].join()") == "-1,1,")
            server.setReply(.page("new"))
            run(tab, "x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("x.responseText") == "new")
        }
    }

    @Test func aSlowServerRunsIntoTheTimeout() async throws {
        try await open(reply: .silence) { tab, _ in
            run(tab, "var x = watched(); x.open('GET', '/xhr/m'); x.timeout = 30; x.send();")
            #expect(await wait(tab, "log.indexOf('loadend') !== -1"))
            #expect(tab.rootFrame.js.evaluate("log.join() + x.status") == "1,loadstart,4,timeout,loadend0")
        }
    }

    @Test func anAnswerForThePreviousPageIsDropped() async throws {
        try await open(reply: .silence) { tab, server in
            let old: JSRuntime = tab.rootFrame.js
            let before: Int = server.requests.count
            old.run(script: "test", code: "var x = watched(); x.open('GET', '/xhr/n'); x.send();")
            #expect(await ScriptedSite.wait({ server.requests.count > before }))
            server.setReply(.page("<p>next</p>"))
            tab.load(tab.url.resolve("/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(old.evaluate("log.join()") == "1,loadstart")
        }
    }

    // MARK: - Helpers

    private func run(_ tab: BrowserTab, _ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    private func wait(_ tab: BrowserTab, _ condition: String) async -> Bool {
        return await ScriptedSite.wait({ tab.rootFrame.js.evaluate(condition) == true })
    }

    private func open(reply: LocalPageServer.Reply, _ check: (BrowserTab, LocalPageServer) async throws -> Void) async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            run(tab, Self.setUp)
            server.setReply(reply)
            try await check(tab, server)
        }
    }
}
