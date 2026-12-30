import Testing

@testable import Engine
@testable import TestSupport

// ECMAScript §28.2
@Suite(.serialized)
@MainActor
struct ProxyTests {
    @Test(arguments: [
        ("[typeof Proxy, Proxy.name, Proxy.length, 'prototype' in Proxy, Object.getPrototypeOf(Proxy) === Function.prototype]", "function,Proxy,2,false,true"),
        ("Object.getOwnPropertyNames(Proxy).sort()", "length,name,revocable"), ("[Proxy.revocable.name, Proxy.revocable.length]", "revocable,2"),
        ("[Proxy, Proxy.revocable].map(function (f) { return Function.prototype.toString.call(f).replace(/\\s+/g, ' '); })", "function Proxy() { [native code] },function revocable() { [native code] }"),
        ("['Proxy', 'revocable'].map(function (n, i) { var d = Object.getOwnPropertyDescriptor(i ? Proxy : window, n); return [d.writable, d.enumerable, d.configurable]; })", "true,false,true,true,false,true"),
        ("var p = new Proxy({ a: 1 }, { get: function (t, n) { return n + t[n]; } }); [p.a, p.b, typeof p]", "a1,bundefined,object"),
        ("var r = Proxy.revocable({ a: 1 }, {}), a = r.proxy.a; r.revoke(); [a, Object.keys(r), nameOf(function () { r.proxy.a; })]", "1,proxy,revoke,TypeError"),
        ("[nameOf(function () { Proxy({}, {}); }), nameOf(function () { new Proxy(); }), nameOf(function () { new Proxy({}, 1); }), nameOf(function () { class A extends Proxy {} })]", "TypeError,TypeError,TypeError,TypeError"),
        ("Reflect.construct(Proxy, [{ a: 1 }, {}]).a", "1"),
    ])
    func aPageSeesTheStandardOne(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: IframePage.errorName)
        let quoted: String = code.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        #expect(js.evaluate("String(eval(\"\(quoted)\"))") == expected)
    }

    @Test func printingWorksWhenAPageChangesWeakSet() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        #expect(JSRuntime(frame: page.frame).evaluate("""
            var ran = 0; WeakSet.prototype.has = WeakSet.prototype.add = function () { ran++; return this; };
            console.log(new Proxy({}, { getPrototypeOf: function () { ran++; return null; } })); ran
        """) == 0)
    }
}
