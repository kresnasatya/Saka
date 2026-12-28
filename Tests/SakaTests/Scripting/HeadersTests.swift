import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct HeadersTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    @Test(arguments: [
        ("var h = new Headers({ 'X-B': ' two ', a: 1 }); h.append('x-b', 'three'); [h.get('X-B'), h.get('A'), h.get('none'), h.has('x-b'), h.has('c')].map(String)", "two, three,1,null,true,false"),
        ("var h = new Headers([['b', '1'], ['a', '2'], ['B', '3']]); Array.from(h).map(String)", "a,2,b,1, 3"),
        ("var h = new Headers({ a: 1, b: 2 }); h.set('A', '9'); h.delete('B'); h.set('c', 3); Array.from(h.entries()).join('|')", "a,9|c,3"),
        ("var h = new Headers([['set-cookie', 'a=1'], ['x', '0'], ['Set-Cookie', 'b=2']]); [h.getSetCookie().join('+'), Array.from(h.keys()).join('+'), h.get('set-cookie')]", "a=1+b=2,set-cookie+set-cookie+x,a=1, b=2"),
        ("var h = new Headers({ a: 1 }), seen = [], receiver = {}; h.forEach(function (v, k, all) { seen.push(k + v + (all === h) + (this === receiver)); }, receiver); new Headers(h).get('a') + seen", "1a1truetrue"),
        ("var h = new Headers(); [Object.prototype.toString.call(h), Object.prototype.toString.call(h.keys()), h[Symbol.iterator] === h.entries]", "[object Headers],[object Headers Iterator],true"),
        ("var h = new Headers({ a: 1 }), seen = []; for (var p of h) { seen.push(p[0]); if (p[0] === 'a') h.append('b', 1); } seen", "a,b"),
    ])
    func aListOfHeaders(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        "new Headers({ 'a b': 1 })", "new Headers({ '': 1 })", "new Headers({ a: 'x\\ny' })", "new Headers({ a: '\\u0100' })", "new Headers([['a']])", "new Headers(5)", "new Headers(null)",
        "new Headers().get('a b')", "new Headers().append('a')", "Headers.prototype.get.call({}, 'a')", "Headers()",
    ])
    func wrongHeadersThrow(code: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == "TypeError")
    }

    private func evaluate(_ code: String) -> String? {
        return Self.js.evaluate("String((0, eval)(`\(code.replacingOccurrences(of: "\\", with: "\\\\"))`))")
    }
}
