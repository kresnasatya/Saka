import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RequestTests {
    private static let page: LayoutTestPage = {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL("https://site.example/page"))
        return page
    }()
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    @Test(arguments: [
        ("var r = new Request('/a#b'); [r.method, r.url, r.mode, r.credentials, r.redirect, r.cache, r.referrer, r.referrerPolicy, r.integrity, r.keepalive, r.destination, r.body, r.bodyUsed, r.signal.aborted].map(String)",
         "GET,https://site.example/a#b,cors,same-origin,follow,default,about:client,,,false,,null,false,false"),
        ("var r = new Request('/a', { method: 'post', body: 'x', headers: { A: 1 }, mode: 'same-origin', credentials: 'omit', redirect: 'error', referrer: '', integrity: 'sha256-x' }); [r.method, r.mode, r.credentials, r.redirect, r.referrer, r.integrity, r.headers.get('a'), r.headers.get('content-type')]",
         "POST,same-origin,omit,error,,sha256-x,1,text/plain;charset=UTF-8"),
        ("var a = new Request('/a', { method: 'PUT', body: 'x', headers: { A: 1 } }), b = new Request(a, { headers: { B: 2 } }); [b.method, b.url === a.url, b.headers.get('a'), b.headers.get('b'), a.bodyUsed, b.bodyUsed].map(String)", "PUT,true,null,2,true,false"),
        ("var r = new Request('/a', { headers: { Host: 'x', Cookie: 'x', 'Sec-A': 'x', Ok: '1' } }); Array.from(r.headers.keys())", "ok"),
        ("var r = new Request('/a', { mode: 'no-cors', headers: { Accept: 'a', 'X-Own': '1', 'Content-Type': 'application/json' } }); Array.from(r.headers.keys())", "accept"),
        ("var c = new AbortController(), r = new Request('/a', { signal: c.signal }); c.abort('why'); [r.signal === c.signal, r.signal.aborted, r.signal.reason, r.clone().signal.aborted]", "false,true,why,true"),
        ("[new Request('/a', { referrer: '/from' }).referrer, new Request('/a', { referrer: 'https://other.example/' }).referrer]", "https://site.example/from,about:client"),
        ("[new Request('/a', { method: 'patch' }).method, new Request('/a', { method: 'delete' }).method]", "patch,DELETE"),
    ])
    func aRequestDescribesWhatIsSent(code: String, expected: String) {
        #expect(evaluate("String(\(statement(code)))") == expected)
    }

    @Test(arguments: [
        "new Request()", "new Request('https://')", "new Request('https://me:secret@site.example/')", "new Request('/a', { method: 'TRACE' })", "new Request('/a', { method: 'a b' })",
        "new Request('/a', { body: 'x' })", "new Request('/a', { method: 'HEAD', body: 'x' })", "new Request('/a', { mode: 'navigate' })", "new Request('/a', { mode: 'other' })", "new Request('/a', { credentials: 'all' })",
        "new Request('/a', { cache: 'only-if-cached' })", "new Request('/a', { mode: 'no-cors', method: 'PUT' })", "new Request('/a', { signal: {} })", "new Request('/a', { method: 'POST', body: new ReadableStream() })",
        "new Request('/a', { window: 1 })", "Request.prototype.url", "var r = new Request('/a', { method: 'POST', body: 'x' }); r.text(); r.clone()", "var r = new Request('/a', { method: 'POST', body: 'x' }); r.text(); new Request(r)",
    ])
    func wrongRequestsThrow(code: String) {
        #expect(evaluate("(function () { try { \(code); } catch (error) { return error.name; } return 'none'; })()") == "TypeError")
    }

    private func statement(_ code: String) -> String {
        guard let last: Range<String.Index> = code.range(of: "; ", options: .backwards), code.hasPrefix("var") else { return code }
        return "(function () { \(code[..<last.upperBound])return \(code[last.upperBound...]) })()"
    }

    private func evaluate(_ code: String) -> String? {
        return Self.js.evaluate(code)
    }
}
