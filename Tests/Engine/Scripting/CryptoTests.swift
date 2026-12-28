import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CryptoTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // MARK: - getRandomValues

    @Test(arguments: [
        "Int8Array", "Uint8Array", "Uint8ClampedArray", "Int16Array", "Uint16Array", "Int32Array", "Uint32Array", "BigInt64Array", "BigUint64Array",
    ])
    func fillsEveryByteOfAnIntegerArrayAndReturnsIt(type: String) {
        #expect(evaluate("""
            var array = new \(type)(4096 / \(type).BYTES_PER_ELEMENT);
            var same = crypto.getRandomValues(array) === array;
            var seen = new Set(new Uint8Array(array.buffer));
            var quarters = [0, 1, 2, 3].every(function (i) {
              return new Uint8Array(array.buffer, i * 1024, 1024).some(function (byte) { return byte !== 0; });
            });
            String(same && quarters && seen.size > 200)
        """) == "true")
    }

    @Test func aViewLeavesTheRestOfItsBufferAlone() {
        #expect(evaluate("""
            var buffer = new ArrayBuffer(96);
            crypto.getRandomValues(new Uint16Array(buffer, 32, 16));
            var filled = function (start) {
              return new Uint8Array(buffer, start, 32).some(function (byte) { return byte !== 0; });
            };
            [filled(0), filled(32), filled(64)].join('|')
        """) == "false|true|false")
    }

    @Test func everyCallGivesNewValues() {
        #expect(evaluate("""
            var first = crypto.getRandomValues(new Uint8Array(32)).join();
            String(first !== crypto.getRandomValues(new Uint8Array(32)).join())
        """) == "true")
    }

    @Test(arguments: ["new Uint8Array(0)", "new Uint8Array(65536)", "new Uint32Array(16384)", "new (class Bytes extends Uint8Array {})(8)"])
    func acceptsAnyLengthUpToTheLimit(array: String) {
        #expect(evaluate("var array = \(array); String(crypto.getRandomValues(array) === array)") == "true")
    }

    @Test(arguments: [
        ("", "TypeError"), ("undefined", "TypeError"), ("null", "TypeError"), ("8", "TypeError"), ("[0, 0]", "TypeError"),
        ("new ArrayBuffer(8)", "TypeError"), ("{ length: 8, byteLength: 8 }", "TypeError"),
        ("new DataView(new ArrayBuffer(8))", "TypeMismatchError"), ("new Float32Array(2)", "TypeMismatchError"),
        ("new Float64Array(2)", "TypeMismatchError"), ("new Float64Array(65536)", "TypeMismatchError"),
        ("new Uint8Array(65537)", "QuotaExceededError"), ("new Uint32Array(16385)", "QuotaExceededError"),
    ])
    func refuses(argument: String, expected: String) {
        #expect(evaluate("""
            var name = 'none'; try { crypto.getRandomValues(\(argument)); } catch (e) { name = e.name; } name
        """) == expected)
    }

    @Test func aRefusedArrayKeepsItsValues() {
        #expect(evaluate("""
            var array = new Uint8Array(65537), name = 'none';
            try { crypto.getRandomValues(array); } catch (e) { name = e.name; }
            name + '|' + array.every(function (byte) { return byte === 0; })
        """) == "QuotaExceededError|true")
    }

    // MARK: - randomUUID

    @Test func everyUUIDIsAVersion4UUIDAndDifferent() {
        #expect(evaluate("""
            var form = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
            var seen = new Set();
            for (var i = 0; i < 200; i++) seen.add(crypto.randomUUID());
            String(seen.size === 200 && Array.from(seen).every(function (id) { return form.test(id); }))
        """) == "true")
    }

    // MARK: - The crypto object

    @Test func theObjectIsOnTheWindowAndCannotBeReplaced() {
        #expect(evaluate("""
            var before = window.crypto;
            window.crypto = null;
            String(before === crypto && self.crypto === before && before instanceof Crypto)
        """) == "true")
        #expect(evaluate("var name = 'none'; try { new Crypto(); } catch (e) { name = e.name; } name") == "TypeError")
    }

    // MARK: - The native source

    @Test(arguments: [("-1", 0), ("NaN", 0), ("16", 16), ("65537", 65536), ("Infinity", 65536)])
    func aPageCannotCrashTheSourceWithABadCount(count: String, expected: Int) {
        let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine()
        ScriptBasicsBridge().register(on: engine)
        let found: Int? = try? engine.evaluate("_randomBytes(\(count)).length")
        #expect(found == expected)
    }

    private func evaluate(_ code: String) -> String? {
        return Self.js.evaluate(code)
    }
}
