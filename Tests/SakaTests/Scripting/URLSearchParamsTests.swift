import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct URLSearchParamsTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // MARK: - Making one

    @Test(arguments: [
        ("'a=1&b=2&a=3'", "a=1&b=2&a=3"), ("'?a=1'", "a=1"), ("'??a=1'", "%3Fa=1"), ("''", ""), ("undefined", ""), ("null", "null="), ("'a&=b&&c='", "a=&=b&c="), ("'a=b=c'", "a=b%3Dc"),
        ("'a=x+y%20z%2B'", "a=x+y+z%2B"), ("'a=%zz%4'", "a=%25zz%254"), ("'a=%FF%e4%bd'", "a=%EF%BF%BD%EF%BF%BD"), ("'a=%C3%A9é'", "a=%C3%A9%C3%A9"), ("'a=%EF%BB%BFx'", "a=%EF%BB%BFx"),
        ("{ a: 1, b: 'x y' }", "a=1&b=x+y"), ("[['a', 1], ['a', 2]]", "a=1&a=2"), ("new Map([['a', 'b']])", "a=b"), ("new URLSearchParams('a=1&a=2')", "a=1&a=2"), ("[]", ""), ("{}", ""),
        ("{ \"*-._~!'()\": '\\ud800' }", "*-._%7E%21%27%28%29=%EF%BF%BD"), ("'a=😀'", "a=%F0%9F%98%80"),
    ])
    func itReadsAndWritesForms(code: String, expected: String) {
        #expect(evaluate("String(new URLSearchParams(\(code)))") == expected)
    }

    @Test(arguments: [
        "new URLSearchParams([['a']])", "new URLSearchParams([['a', 'b', 'c']])", "new URLSearchParams([1])", "URLSearchParams()", "new URLSearchParams({ [Symbol('x')]: 1 })",
        "new URLSearchParams().get()", "new URLSearchParams().append('a')", "new URLSearchParams().set('a')", "new URLSearchParams().has()", "new URLSearchParams().delete()",
        "new URLSearchParams().forEach(1)", "URLSearchParams.prototype.get.call({}, 'a')", "URLSearchParams.prototype.size",
    ])
    func wrongUsesThrow(code: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == "TypeError")
    }

    // MARK: - Reading and changing

    @Test func valuesCanBeRead() {
        #expect(evaluate("""
            var p = new URLSearchParams('a=1&b=2&a=3');
            [p.get('a'), p.get('x'), p.getAll('a').join('+'), p.getAll('x').length, p.has('b'), p.has('b', '2'), p.has('b', '3'), p.has('b', undefined), p.size].map(String).join()
        """) == "1,null,1+3,0,true,true,false,true,3")
    }

    @Test(arguments: [
        ("p.append('c', 4)", "a=1&b=2&a=3&c=4"), ("p.delete('a')", "b=2"), ("p.delete('a', '3')", "a=1&b=2"), ("p.delete('a', undefined)", "b=2"), ("p.set('a', 'x')", "a=x&b=2"),
        ("p.set('n', 'x')", "a=1&b=2&a=3&n=x"), ("p.sort()", "a=1&a=3&b=2"), ("p.append('ﬃ', ''); p.append('🌈', ''); p.sort()", "a=1&a=3&b=2&%F0%9F%8C%88=&%EF%AC%83="),
    ])
    func valuesCanBeChanged(code: String, expected: String) {
        #expect(evaluate("var p = new URLSearchParams('a=1&b=2&a=3'); \(code); p.toString()") == expected)
    }

    @Test func itCanBeWalkedThrough() {
        #expect(evaluate("""
            var p = new URLSearchParams('a=1&b=2'), seen = [], receiver = {};
            for (var pair of p) seen.push(pair.join('='));
            p.forEach(function (value, name, all) { seen.push(name + value + (all === p) + (this === receiver)); }, receiver);
            seen.push(Array.from(p.keys()).join('+'), Array.from(p.values()).join('+'), p.entries === p[Symbol.iterator], Object.prototype.toString.call(p), Object.prototype.toString.call(p.keys()));
            seen.join()
        """) == "a=1,b=2,a1truetrue,b2truetrue,a+b,1+2,true,[object URLSearchParams],[object URLSearchParams Iterator]")
    }

    @Test func whatIsAddedOnTheWayIsVisitedToo() {
        #expect(evaluate("var p = new URLSearchParams('a=1'), seen = []; for (var pair of p) { seen.push(pair[0]); if (p.size < 3) p.append('b' + p.size, ''); } seen.join()") == "a,b1,b2")
    }

    // MARK: - With an address

    @Test func theAddressAndItsParametersStayTheSame() {
        #expect(evaluate("""
            var u = new URL('https://a.example/p?x=1&y=2#h'), p = u.searchParams, seen = [p === u.searchParams, p.get('x')];
            p.set('x', 'a b'); seen.push(u.search, u.href);
            u.search = '?z=%26'; seen.push(p.get('z'), p.has('x'), p === u.searchParams);
            p.delete('z'); seen.push(u.href);
            u.href = 'https://b.example/?q=5'; seen.push(p.get('q'));
            u.search = ''; seen.push(p.size, u.href); seen.join(' ')
        """) == "true 1 ?x=a+b&y=2 https://a.example/p?x=a+b&y=2#h & false true https://a.example/p#h 5 0 https://b.example/")
    }

    // MARK: - Elsewhere

    @Test func workersHaveIt() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var got, w = new Worker(URL.createObjectURL(new Blob(["postMessage(new URL('https://a.example/?a=1').searchParams.get('a') + new URLSearchParams({ b: 2 }))"])));
                w.onmessage = function (e) { got = e.data; };
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got === '1b=2'") == true }))
        }
    }

    @Test func aRequestSendsItAsAForm() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            tab.rootFrame.js.run(script: "test", code: "var x = new XMLHttpRequest(); x.open('POST', '/form', false); x.send(new URLSearchParams({ a: 'b c' }));")
            #expect(server.requests.last?.method == "POST")
            #expect(server.requests.last?.body == "a=b+c")
        }
    }

    private func evaluate(_ code: String) -> String? {
        return Self.js.evaluate(code)
    }
}
