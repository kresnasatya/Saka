import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct ResponseTests {
    @Test(arguments: [
        ("var r = new Response('x', { status: 404, statusText: 'No', headers: { A: 1 } }); [r.status, r.ok, r.statusText, r.type, r.url, r.redirected, r.headers.get('a'), r.headers.get('content-type')]", "404,false,No,default,,false,1,text/plain;charset=UTF-8"),
        ("var r = new Response(); [r.status, r.ok, r.body, r.bodyUsed].map(String)", "200,true,null,false"), ("var r = Response.error(); [r.type, r.status, r.ok]", "error,0,false"),
        ("var r = Response.redirect('/b', 301); [r.status, r.headers.get('location')]", "301,https://site.example/b"), ("var r = Response.json({ a: 1 }, { status: 201 }); [r.status, r.headers.get('content-type')]", "201,application/json"),
        ("[new Response(new Blob(['x'], { type: 'a/b' })).headers.get('content-type'), new Response(new URLSearchParams('a=1')).headers.get('content-type'), new Response(new Uint8Array(1)).headers.get('content-type')].map(String)", "a/b,application/x-www-form-urlencoded;charset=UTF-8,null"),
        ("var r = new Response('x'); [r.body instanceof ReadableStream, r.body === r.body, r.body.locked, r.bodyUsed]", "true,true,false,false"),
    ])
    func aResponseDescribesAnAnswer(code: String, expected: String) {
        #expect(runtime().evaluate("String(\(Self.statement(code)))") == expected)
    }

    @Test(arguments: [
        ("new Response('x', { status: 199 })", "RangeError"), ("new Response('x', { status: 600 })", "RangeError"), ("new Response('x', { status: 204 })", "TypeError"), ("new Response(null, { statusText: 'a\\nb' })", "TypeError"),
        ("Response.redirect('/a', 200)", "RangeError"), ("Response.redirect('https://')", "TypeError"), ("Response.json(undefined)", "TypeError"), ("Response.error().headers.set('a', 'b')", "TypeError"),
        ("var r = new Response('x'); r.text(); r.clone()", "TypeError"), ("var r = new Response('x'); r.body.getReader(); r.clone()", "TypeError"), ("Response.prototype.status", "TypeError"),
    ])
    func wrongResponsesThrow(code: String, expected: String) {
        #expect(runtime().evaluate("(function () { try { \(code); } catch (error) { return error.name; } return 'none'; })()") == expected)
    }

    @Test(arguments: [
        ("new Response('caf\u{e9}').text()", "caf\u{e9}"), ("new Response('{\"a\":[1,2]}').json().then(function (v) { return v.a[1]; })", "2"), ("new Response('{').json().catch(function (e) { return e.name; })", "SyntaxError"),
        ("new Response(new Uint8Array([0, 255, 10])).arrayBuffer().then(function (b) { return b instanceof ArrayBuffer && new Uint8Array(b).join(); })", "0,255,10"),
        ("new Response(new Uint8Array([1, 2]).subarray(1)).bytes().then(function (b) { return b.join(); })", "2"), ("new Response('ab', { headers: { 'Content-Type': 'A/b' } }).blob().then(function (b) { return b.size + b.type; })", "2a/b"),
        ("new Response().text().then(function (t) { return '[' + t + ']'; })", "[]"), ("new Response(new Uint8Array([0xef, 0xbb, 0xbf, 65])).text()", "A"),
        ("(function () { var r = new Response('x'); return r.text().then(function () { return r.text(); }).catch(function (e) { return e.name + r.bodyUsed; }); })()", "TypeErrortrue"),
        ("(function () { var r = new Response('x'), c = r.clone(); return Promise.all([r.text(), c.text()]).then(String); })()", "x,x"),
        ("(function () { var r = new Response('x'); r.body; var c = r.clone(); return Promise.all([r.text(), c.text()]).then(String); })()", "x,x"),
        ("(function () { var r = new Response('ab'), reader = r.body.getReader(); return reader.read().then(function (p) { return p.value.join() + p.done + r.bodyUsed; }); })()", "97,98falsetrue"),
        ("new Response(new ReadableStream({ start: function (c) { c.enqueue(new Uint8Array([65])); c.enqueue(new Uint8Array([66])); c.close(); } })).text()", "AB"),
        ("new Response(new ReadableStream({ start: function (c) { c.enqueue('text'); c.close(); } })).text().catch(function (e) { return e.name; })", "TypeError"),
        ("new Response(new ReadableStream({ start: function (c) { c.error(new RangeError('x')); } })).text().catch(function (e) { return e.name; })", "RangeError"),
        ("(function () { var bytes = new Uint8Array([65]), r = new Response(bytes); bytes[0] = 66; return r.text(); })()", "A"), ("Response.prototype.text.call({}).catch(function (e) { return e.name; })", "TypeError"),
    ])
    func aBodyIsReadOnce(code: String, expected: String) async {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: "var got; \(code).then(function (v) { got = String(v); }, function (e) { got = 'failed ' + e; });")
        #expect(await ScriptedSite.wait({ js.evaluate("got !== undefined") == true }))
        #expect(js.evaluate("got") == expected)
    }

    private static func statement(_ code: String) -> String {
        guard let last: Range<String.Index> = code.range(of: "; ", options: .backwards), code.hasPrefix("var") else { return code }
        return "(function () { \(code[..<last.upperBound])return \(code[last.upperBound...]) })()"
    }

    private func runtime() -> JSRuntime {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setURL(WebURL("https://site.example/page"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        Self.kept = page
        return page.frame.js
    }

    private static var kept: LayoutTestPage? = nil
}
