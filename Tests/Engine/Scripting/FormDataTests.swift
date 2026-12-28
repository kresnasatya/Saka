import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FormDataTests {
    private static let form: String = """
        <form id="f"><input name="a" value="1"><input name="a" value="2"><input name="off" value="x" disabled><input value="nameless"><input type="checkbox" name="no"><input type="checkbox" name="yes" checked>\
        <input type="file" name="doc"><textarea name="area">x</textarea><select name="s"><option value="1">one</option><option value="2" selected>two</option></select><button id="go" name="how" value="button">send</button></form><button id="out">x</button>
        """

    // MARK: - File

    @Test(arguments: [
        ("var x = new File(['a', new Uint8Array([98])], 'n.txt', { type: 'Text/Plain', lastModified: 5.7 }); [x.name, x.size, x.type, x.lastModified, x instanceof Blob, Object.prototype.toString.call(x)]", "n.txt,2,text/plain,5,true,[object File]"),
        ("var before = Date.now(), x = new File([], 'n'); x.lastModified >= before && x.type === '' && x.size === 0", "true"), ("var x = structuredClone(new File(['ab'], 'n', { type: 'a/b', lastModified: 3 })); [x instanceof File, x.name, x.type, x.lastModified, x.size]", "true,n,a/b,3,2"),
        ("[new File(['a'], 'n').slice() instanceof File, structuredClone(new Blob(['a'])) instanceof File]", "false,false"),
        ("nameOf(function () { new File(['a']); })", "TypeError"), ("nameOf(function () { new File('a', 'n'); })", "TypeError"), ("nameOf(function () { File.prototype.name; })", "TypeError"),
    ])
    func aFileIsABlobWithAName(code: String, expected: String) {
        expect(code, expected)
    }

    // MARK: - The list

    @Test(arguments: [
        ("var d = new FormData(); d.append('b', 1); d.append('a', 'x'); d.append('b', null); [Array.from(d).join('|'), d.get('b'), d.getAll('b').length, d.get('none'), d.has('a'), d.has('c')].map(String)", "b,1|a,x|b,null,1,2,null,true,false"),
        ("var d = new FormData(); d.append('a', 1); d.append('b', 2); d.append('a', 3); d.set('a', 4); d.set('c', 5); d.delete('b'); Array.from(d.entries()).join('|')", "a,4|c,5"),
        ("var d = new FormData(); d.append('f', new Blob(['ab'], { type: 'a/b' })); var x = d.get('f'); [x instanceof File, x.name, x.type, x.size, d.get('f') === x]", "true,blob,a/b,2,true"),
        ("var d = new FormData(), n = new File(['ab'], 'n'); d.append('f', n); d.append('g', n, 'other'); [d.get('f') === n, d.get('g').name, d.get('g').size]", "true,other,2"),
        ("var d = new FormData(), seen = []; d.append('a', 1); d.forEach(function (v, k, all) { seen.push(k + v + (all === d)); }); [seen, Array.from(d.keys()), Array.from(d.values()), String(d)]", "a1true,a,1,[object FormData]"),
        ("var d = new FormData(); d.append('\\ud800', '\\udfff'); d.get('\\ufffd') === '\\ufffd'", "true"),
        ("nameOf(function () { new FormData().append('a'); })", "TypeError"), ("nameOf(function () { new FormData().append('a', 'b', 'c'); })", "TypeError"), ("nameOf(function () { FormData(); })", "TypeError"),
        ("nameOf(function () { FormData.prototype.get.call({}, 'a'); })", "TypeError"), ("nameOf(function () { structuredClone(new FormData()); })", "DataCloneError"),
    ])
    func entriesAreKeptInOrder(code: String, expected: String) {
        expect(code, expected)
    }

    // MARK: - From a form

    @Test(arguments: [
        ("Array.from(new FormData(f), function (p) { return p[0] + '=' + (p[1] instanceof File ? 'file:' + p[1].name + p[1].size + p[1].type : p[1]); }).join('&')", "a=1&a=2&yes=on&doc=file:0application/octet-stream&area=x&s=2"), ("new FormData(f, go).get('how')", "button"), ("new FormData(f, null).get('how')", "null"),
        ("var seen; f.addEventListener('formdata', function (e) { seen = [e instanceof FormDataEvent, e.formData instanceof FormData, e.bubbles, e.cancelable, e.isTrusted]; e.formData.append('added', '1'); }); var d = new FormData(f); [seen, d.get('added')]", "true,true,true,false,true,1"),
        ("var seen; f.addEventListener('formdata', function () { seen = nameOf(function () { new FormData(f); }); }); new FormData(f); [seen, new FormData(f).get('a')]", "InvalidStateError,1"),
        ("nameOf(function () { new FormData(document.body); })", "TypeError"), ("nameOf(function () { new FormData(null); })", "TypeError"), ("nameOf(function () { new FormData(f, document.body); })", "TypeError"),
        ("nameOf(function () { new FormData(f, document.getElementById('out')); })", "NotFoundError"), ("nameOf(function () { new FormDataEvent('formdata'); })", "TypeError"), ("var d = new FormData(); new FormDataEvent('x', { formData: d }).formData === d", "true"),
    ])
    func aFormGivesItsEntries(code: String, expected: String) {
        expect(code, expected)
    }

    // MARK: - As a body

    // HTML §4.10.22.8 and RFC 7578 §4
    @Test func theBodyHasOnePartForEachEntry() async {
        let shown: String? = await result("""
            var d = new FormData(); d.append('a"b\\nc', 'one\\ntwo'); d.append('f', new File([new Uint8Array([0, 255])], 'x"y.bin')); d.append('é', new File(['t'], 'ü.txt', { type: 'text/plain' }));
            var r = new Response(d), type = r.headers.get('content-type'), mark = type.slice(type.indexOf('=') + 1);
            r.arrayBuffer().then(function (b) { return type.split(mark).join('B') + '#' + Array.from(new Uint8Array(b), function (c) { return String.fromCharCode(c); }).join('').split(mark).join('B').replace(/\\r\\n/g, '~'); })
            """)
        let expected: String = "multipart/form-data; boundary=B#--B~Content-Disposition: form-data; name=\"a%22b%0D%0Ac\"~~one~two~--B~Content-Disposition: form-data; name=\"f\"; filename=\"x%22y.bin\"~Content-Type: application/octet-stream~~\u{0}\u{ff}~"
            + "--B~Content-Disposition: form-data; name=\"\u{c3}\u{a9}\"; filename=\"\u{c3}\u{bc}.txt\"~Content-Type: text/plain~~t~--B--~"
        #expect(shown == expected)
    }

    @Test(arguments: [
        ("var d = new FormData(); d.append('a\"b', 'x\\r\\ny'); d.append('e', ''); d.append('f', new File([new Uint8Array([13, 10, 255])], 'ü', { type: 'a/b' })); new Response(d).formData().then(function (g) { var x = g.get('f'); return x.arrayBuffer().then(function (b) { return [g.get('a\"b') === 'x\\r\\ny', g.get('e') === '', x.name, x.type, new Uint8Array(b).join('+')]; }); })", "true,true,\u{fc},a/b,13+10+255"),
        ("new Response(new FormData()).formData().then(function (g) { return Array.from(g).length; })", "0"), ("new Response(new URLSearchParams('a=1&a=%C3%A9')).formData().then(function (g) { return g.getAll('a'); })", "1,\u{e9}"),
        ("new Request('/x', { method: 'POST', body: new FormData(f) }).formData().then(function (g) { return g.get('s'); })", "2"),
        ("new Response('--B\\r\\ncontent-disposition: form-data; name=a; filename=\"n\"\\r\\n\\r\\nx\\r\\n--B--', { headers: { 'Content-Type': 'Multipart/Form-Data; boundary=\"B\"' } }).formData().then(function (g) { return g.get('a').name + g.get('a').type; })", "ntext/plain"),
        ("new Response('x', { headers: { 'Content-Type': 'multipart/form-data; boundary=B' } }).formData().catch(function (e) { return e.name; })", "TypeError"), ("new Response('--B\\r\\n\\r\\nx\\r\\n--B--', { headers: { 'Content-Type': 'multipart/form-data; boundary=B' } }).formData().catch(function (e) { return e.name; })", "TypeError"),
        ("new Response('--B\\r\\nContent-Disposition: form-data; name=\"a\"\\r\\n\\r\\nx', { headers: { 'Content-Type': 'multipart/form-data; boundary=B' } }).formData().catch(function (e) { return e.name; })", "TypeError"),
        ("new Response('--B--', { headers: { 'Content-Type': 'multipart/form-data' } }).formData().catch(function (e) { return e.name; })", "TypeError"), ("new Response('a=1').formData().catch(function (e) { return e.name; })", "TypeError"),
    ])
    func aBodyIsReadAsAForm(code: String, expected: String) async {
        #expect(await result(code) == expected)
    }

    // MARK: - Over the network

    @Test func fetchAndXMLHttpRequestSendForms() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(Self.form))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            let js: JSRuntime = tab.rootFrame.js
            for (index, code) in ["fetch('/send', { method: 'POST', body: new FormData(document.getElementById('f')) });", "var x = new XMLHttpRequest(); x.open('POST', '/send'); x.send(new FormData(document.getElementById('f')));"].enumerated() {
                let before: Int = server.requests.count
                js.run(script: "test \(index)", code: code)
                #expect(await ScriptedSite.wait({ server.requests.count > before }))
                let head: String = try #require(server.heads.last)
                let boundary: Substring = try #require(head.split(separator: "boundary=").last?.prefix(while: { !$0.isWhitespace }))
                let body: String = try #require(server.requests.last).body
                #expect(head.lowercased().contains("content-type: multipart/form-data; boundary="))
                #expect(body.hasPrefix("--\(boundary)\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\n1\r\n") && body.hasSuffix("--\(boundary)--\r\n"))
            }
        }
    }

    @Test func aWorkerHasFormDataWithoutForms() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(Self.form))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var got, w = new Worker(URL.createObjectURL(new Blob(["var d = new FormData(); d.append('a', new File(['x'], 'n')); var name; try { new FormData({}); } catch (e) { name = e.name; } new Response(d).formData().then(function (g) { postMessage(g.get('a').name + name); });"])));
                w.onmessage = function (e) { got = e.data; };
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got !== undefined") == true }))
            #expect(js.evaluate("got") == "nTypeError")
        }
    }

    // MARK: - Helpers

    private func expect(_ code: String, _ expected: String) {
        withPage({ js in
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("(function () { try { return String((0, eval)(__code)); } catch (error) { return error.name + ': ' + error.message; } })()") == expected)
        })
    }

    private func result(_ code: String) async -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.form, rules: "")
        let js: JSRuntime = open(page)
        js.engine.setGlobal("__code", .string(code))
        js.run(script: "test", code: "var got; (0, eval)(__code).then(function (v) { got = String(v); }, function (e) { got = 'failed ' + e; });")
        _ = await ScriptedSite.wait({ js.evaluate("got !== undefined") == true })
        return js.evaluate("got")
    }

    private func withPage(_ check: (JSRuntime) -> Void) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.form, rules: "")
        withExtendedLifetime(page, { check(open(page)) })
    }

    private func open(_ page: LayoutTestPage) -> JSRuntime {
        page.frame.setURL(WebURL("https://site.example/page"))
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "setUp", code: IframePage.errorName + "var f = document.getElementById('f'), go = document.getElementById('go'); document.querySelector('[name=yes]').checked = true;")
        return js
    }
}
