import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct CrossOriginRequestTests {
    // MARK: - Reading the answer

    @Test(arguments: [
        ("*", nil, false, true), ("PAGE", nil, false, true), ("https://other.example", nil, false, false), (nil, nil, false, false),
        ("*", "true", true, false), ("PAGE", nil, true, false), ("PAGE", "true", true, true),
    ] as [(String?, String?, Bool, Bool)])
    func theServerDecidesWhoReadsTheAnswer(origin: String?, credentials: String?, withCredentials: Bool, isReadable: Bool) async throws {
        try await open { tab, page, other in
            var headers: [String: String] = [:]
            headers["Access-Control-Allow-Origin"] = origin?.replacingOccurrences(of: "PAGE", with: page)
            headers["Access-Control-Allow-Credentials"] = credentials
            other.setReply(.answer(status: 200, headers: headers, body: "secret"))
            #expect(await result(tab, "x.open('GET', other + '/cors/a'); x.withCredentials = \(withCredentials); x.send();")
                == (isReadable ? "load|secret" : "error|"))
            #expect(other.heads.last?.contains("Origin: \(page)\r\n") == true)
        }
    }

    @Test func onlyExposedHeadersAreVisible() async throws {
        try await open { tab, _, other in
            other.setReply(.answer(status: 200, headers: [
                "Access-Control-Allow-Origin": "*", "Access-Control-Expose-Headers": "X-Shown, Set-Cookie", "X-Shown": "1", "X-Hidden": "2",
                "Content-Type": "text/plain", "Set-Cookie": "c=1",
            ], body: ""))
            _ = await result(tab, "x.open('GET', other + '/cors/b'); x.send();")
            #expect(tab.rootFrame.js.evaluate("""
                ['x-shown', 'content-type', 'x-hidden', 'set-cookie'].map(function (n) { return String(x.getResponseHeader(n)); }).join()
            """) == "1,text/plain,null,null")
        }
    }

    // MARK: - Cookies

    @Test func cookiesAreOnlySentAndStoredWhenAsked() async throws {
        try await open(otherHost: "localhost") { tab, page, other in
            other.setReply(.answer(status: 200, headers: [
                "Access-Control-Allow-Origin": page, "Access-Control-Allow-Credentials": "true", "Set-Cookie": "cors=1; Path=/cors",
            ], body: ""))
            _ = await result(tab, "x.open('GET', other + '/cors/c'); x.send();")
            _ = await result(tab, "x.open('GET', other + '/cors/c'); x.withCredentials = true; x.send();")
            _ = await result(tab, "x.open('GET', other + '/cors/c'); x.send();")
            _ = await result(tab, "x.open('GET', other + '/cors/c'); x.withCredentials = true; x.send();")
            #expect(other.cookies.map({ $0?.contains("cors=1") ?? false }) == [false, false, false, true])
        }
    }

    // MARK: - Asking first

    @Test(arguments: [
        "x.open('DELETE', other + '/cors/d'); x.send();",
        "x.open('GET', other + '/cors/d'); x.setRequestHeader('X-Own', '1'); x.send();",
        "x.open('POST', other + '/cors/d'); x.setRequestHeader('Content-Type', 'application/json'); x.send('{}');",
    ])
    func anUnusualRequestIsNotSentWithoutPermission(code: String) async throws {
        try await open { tab, _, other in
            other.setReply(.answer(status: 200, headers: ["Access-Control-Allow-Origin": "*"], body: "x"))
            #expect(await result(tab, code) == "error|")
            #expect(other.requests.map(\.method) == ["OPTIONS"])
        }
    }

    @Test func anUnusualRequestIsSentOnceTheServerAllowsIt() async throws {
        try await open { tab, _, other in
            other.setReply(.answer(status: 200, headers: [
                "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "PUT, DELETE", "Access-Control-Allow-Headers": "x-own, Content-Type",
            ], body: "done"))
            #expect(await result(tab, """
                x.open('PUT', other + '/cors/e'); x.setRequestHeader('X-Own', '1'); x.setRequestHeader('Content-Type', 'application/json'); x.send('{}');
            """) == "load|done")
            #expect(other.requests.map(\.method) == ["OPTIONS", "PUT"])
            let question: String = try #require(other.heads.first).lowercased()
            #expect(question.contains("access-control-request-method: put\r\n"))
            #expect(question.contains("access-control-request-headers: content-type,x-own\r\n"))
            #expect(!question.contains("\r\nx-own:"))
        }
    }

    @Test(arguments: [
        ("*", "*", false, true), ("*", "*", true, false), ("PUT", "*", false, true), ("PUT", "", false, false), ("GET", "x-own", false, false),
    ])
    func aStarOnlyCountsWithoutCredentials(methods: String, headers: String, withCredentials: Bool, isAllowed: Bool) async throws {
        try await open { tab, page, other in
            other.setReply(.answer(status: 204, headers: [
                "Access-Control-Allow-Origin": page, "Access-Control-Allow-Credentials": "true",
                "Access-Control-Allow-Methods": methods, "Access-Control-Allow-Headers": headers,
            ], body: ""))
            #expect(await result(tab, """
                x.open('PUT', other + '/cors/f'); x.withCredentials = \(withCredentials); x.setRequestHeader('X-Own', '1'); x.send();
            """) == (isAllowed ? "load|" : "error|"))
        }
    }

    @Test func anErrorOrARedirectIsNotPermission() async throws {
        try await open { tab, _, other in
            let allow: [String: String] = ["Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "DELETE"]
            other.setReply(.answer(status: 404, headers: allow, body: ""))
            #expect(await result(tab, "x.open('DELETE', other + '/cors/g'); x.send();") == "error|")
            other.setReply(.answer(status: 302, headers: allow.merging(["Location": "/cors/elsewhere"], uniquingKeysWith: { $1 }), body: ""))
            #expect(await result(tab, "x.open('DELETE', other + '/cors/g'); x.send();") == "error|")
            #expect(!other.requests.contains(where: { $0.method == "DELETE" }))
        }
    }

    // MARK: - Redirects

    @Test func aRedirectToAnotherOriginStillNeedsItsPermission() async throws {
        try await open { tab, _, other in
            other.setReply(.answer(status: 200, headers: [:], body: "secret"))
            #expect(await result(tab, "x.open('GET', '/cors/away'); x.send();", redirectingTo: other) == "error|")
            other.setReply(.answer(status: 200, headers: ["Access-Control-Allow-Origin": "*"], body: "open"))
            #expect(await result(tab, "x.open('GET', '/cors/away'); x.send();", redirectingTo: other) == "load|open")
        }
    }

    @Test func anUnusualRequestIsNotCarriedToAnotherOrigin() async throws {
        try await open { tab, _, other in
            other.setReply(.answer(status: 200, headers: ["Access-Control-Allow-Origin": "*"], body: "x"))
            #expect(await result(tab, "x.open('DELETE', '/cors/away'); x.send();", redirectingTo: other) == "error|")
            #expect(other.requests.isEmpty)
        }
    }

    // MARK: - Other schemes

    @Test func aWebPageCannotReadLocalFiles() async throws {
        let path: String = NSTemporaryDirectory() + "cors-\(UUID().uuidString).txt"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try "private".write(toFile: path, atomically: true, encoding: .utf8)
        try await open { tab, _, _ in
            #expect(await result(tab, "x.open('GET', 'file://\(path)'); x.send();") == "error|")
        }
    }

    // MARK: - Helpers

    private let pageServer: LocalPageServer

    init() throws {
        pageServer = try LocalPageServer(reply: .page("<p>x</p>"))
    }

    private func result(_ tab: BrowserTab, _ code: String, redirectingTo target: LocalPageServer? = nil) async -> String? {
        if target != nil, let other: String = tab.rootFrame.js.evaluate("other") {
            pageServer.setReply(.answer(status: 307, headers: ["Location": other + "/cors/landed"], body: ""))
        }
        tab.rootFrame.js.run(script: "test", code: """
            var ended = '', x = new XMLHttpRequest();
            ['load', 'error'].forEach(function (type) { x.addEventListener(type, function () { ended = type + '|' + x.responseText; }); });
            \(code)
        """)
        _ = await ScriptedSite.wait({ tab.rootFrame.js.evaluate("ended !== ''") == true })
        return tab.rootFrame.js.evaluate("ended")
    }

    private func open(otherHost: String = "127.0.0.1", _ check: (BrowserTab, String, LocalPageServer) async throws -> Void) async throws {
        let other: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer {
            other.stop()
            pageServer.stop()
        }
        let otherPort: Int = WebURL(try await other.start()).port
        try await ServedPage.open(pageServer) { tab in
            let page: String = "http://127.0.0.1:\(tab.url.port)"
            tab.rootFrame.js.run(script: "test", code: "var other = 'http://\(otherHost):\(otherPort)'")
            try await check(tab, page, other)
        }
    }
}
