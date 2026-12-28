import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BlobTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // MARK: - Making one

    @Test(arguments: [
        ("new Blob()", "0||"), ("new Blob(undefined, null)", "0||"), ("new Blob([])", "0||"), ("new Blob(['a', 'b\\u00e9'])", "4||97,98,195,169"),
        ("new Blob(['\\ud83d'])", "3||239,191,189"), ("new Blob([1, null, undefined])", "14||49,110,117,108,108,117,110,100,101,102,105,110,101,100"),
        ("new Blob([new Uint8Array([1, 2, 3]).subarray(1), new Uint8Array([4]).buffer, new DataView(new Uint8Array([5, 6]).buffer, 1)])", "4||2,3,4,6"),
        ("new Blob([new Blob(['a'], { type: 'x/y' }), 'b'])", "2||97,98"), ("new Blob(new Set(['a', 'b']))", "2||97,98"),
        ("new Blob(new Uint8Array([7, 10]))", "3||55,49,48"),
        ("new Blob(['a\\r\\nb\\rc\\n'], { endings: 'native' })", "6||97,10,98,10,99,10"), ("new Blob(['\\r\\n'], { endings: 'transparent' })", "2||13,10"),
        ("new Blob([], { type: 'Text/HTML;Charset=UTF-8' })", "0|text/html;charset=utf-8|"), ("new Blob([], { type: 'a\\u00e9' })", "0||"),
        ("new Blob([], { type: 'a\\nb' })", "0||"), ("new Blob([], { type: null })", "0|null|"),
    ])
    func holdsTheBytesItWasMadeFrom(code: String, expected: String) async {
        #expect(await result("var b = \(code); b.arrayBuffer().then(function (a) { done([b.size, b.type, new Uint8Array(a).join()].join('|')); });") == expected)
    }

    @Test(arguments: [
        ("new Blob('abc')", "TypeError"), ("new Blob(null)", "TypeError"), ("new Blob({})", "TypeError"), ("new Blob([], 1)", "TypeError"),
        ("new Blob([], { endings: 'x' })", "TypeError"), ("Blob([])", "TypeError"), ("new Blob([Symbol('x')])", "TypeError"),
        ("new Blob([{ toString: function () { throw new RangeError('x'); } }])", "RangeError"), ("Blob.prototype.size", "TypeError"),
        ("Blob.prototype.slice.call({})", "TypeError"),
    ])
    func refuses(code: String, expected: String) async {
        #expect(await result("try { \(code); done('none'); } catch (error) { done(error.name); }") == expected)
    }

    @Test func laterChangesDoNotReachIt() async {
        #expect(await result("""
            var bytes = new Uint8Array([1, 2]), b = new Blob([bytes]);
            bytes[0] = 9;
            b.arrayBuffer().then(function (first) {
              new Uint8Array(first)[1] = 9;
              return b.arrayBuffer();
            }).then(function (second) { done(new Uint8Array(second).join() + '|' + Object.prototype.toString.call(b)); });
        """) == "1,2|[object Blob]")
    }

    // MARK: - Reading it

    @Test(arguments: [
        ("slice()", "abcdef|"), ("slice(2)", "cdef|"), ("slice(1, 3, 'X/Y')", "bc|x/y"), ("slice(-2)", "ef|"), ("slice(0, -4)", "ab|"),
        ("slice(4, 2)", "|"), ("slice(0, 99)", "abcdef|"), ("slice(-99, 1)", "a|"), ("slice(NaN, 1.5)", "ab|"), ("slice(0.5, 1)", "a|"),
        ("slice(0, null)", "|"), ("slice(0, Infinity)", "abcdef|"), ("slice(0, 1, 'a\\u0001')", "a|"), ("slice(1, 5).slice(1, -1)", "cd|"),
    ])
    func sliceTakesAPart(call: String, expected: String) async {
        #expect(await result("var s = new Blob(['abc', 'def'], { type: 'a/b' }).\(call); s.text().then(function (t) { done(t + '|' + s.type); });") == expected)
    }

    @Test(arguments: [("[0xef, 0xbb, 0xbf, 97]", "a"), ("[97, 0xff]", "a\u{fffd}"), ("[]", "")])
    func textIsReadAsUTF8(bytes: String, expected: String) async {
        #expect(await result("new Blob([new Uint8Array(\(bytes))]).text().then(done);") == expected)
    }

    @Test func readingSomethingElseIsARejection() async {
        #expect(await result("Blob.prototype.text.call({}).then(done, function (error) { done(error.name); });") == "TypeError")
    }

    // MARK: - Copying it

    @Test func aCopyHasTheSameBytesAndType() async {
        #expect(await result("""
            var b = new Blob([new Uint8Array([0, 128, 255])], { type: 'a/b' }), copy = structuredClone({ one: b, two: b });
            copy.one.arrayBuffer().then(function (a) {
              done([copy.one instanceof Blob, copy.one !== b, copy.one === copy.two, copy.one.type, new Uint8Array(a).join()].join('|'));
            });
        """) == "true|true|true|a/b|0,128,255")
    }

    private func result(_ code: String) async -> String? {
        let js: JSRuntime = Self.js
        js.run(script: "test", code: "var answer = undefined; function done(value) { answer = String(value); }\n" + code)
        guard await ScriptedSite.wait({ js.evaluate("answer !== undefined") == true }) else { return nil }
        return js.evaluate("answer")
    }
}
