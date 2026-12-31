import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StructuredDataTests {
    @Test(arguments: [
        ("undefined", "got === undefined"), ("null", "got === null"), ("true", "got === true"), ("''", "got === ''"), ("NaN", "got !== got"),
        ("-0", "1 / got === -Infinity"), ("Infinity", "got === Infinity"), ("12345678901234567890n", "got === 12345678901234567890n"),
        ("'a\\u0000b\\ud800 \\ud83d\\udc4d'", "got === 'a\\u0000b\\ud800 \\ud83d\\udc4d'"),
        ("[1, [2], undefined]", "got.length === 3 && got[1][0] === 2 && 2 in got && got[2] === undefined"),
        ("[1, , 3]", "got.length === 3 && !(1 in got)"),
        ("(function () { var list = new Array(5000000); list[7] = 'x'; list.extra = 1; return list; })()", "got.length === 5000000 && got[7] === 'x' && got.extra === 1"),
        ("{ a: { b: [1] }, 'c d': undefined }", "got.a.b[0] === 1 && 'c d' in got && Object.getPrototypeOf(got) === Object.prototype"),
        ("JSON.parse('{\"__proto__\": 5}')", "Object.keys(got).join() === '__proto__' && Object.getPrototypeOf(got) === Object.prototype"),
        ("new Date(86400000)", "got instanceof Date && got.getTime() === 86400000"), ("new Date(NaN)", "got instanceof Date && isNaN(got)"),
        ("/a\\/b/gi", "got instanceof RegExp && String(got) === '/a\\\\/b/gi'"),
        ("new Map([[{ k: 1 }, 'v'], [NaN, 2]])", "got.size === 2 && got.get(NaN) === 2 && Array.from(got.keys())[0].k === 1"),
        ("new Set([1, 'x'])", "got.has(1) && got.has('x') && got.size === 2"),
        ("Object(5)", "typeof got === 'object' && got.valueOf() === 5"), ("Object('s')", "typeof got === 'object' && got.valueOf() === 's'"),
        ("Object(false)", "typeof got === 'object' && got.valueOf() === false"),
        ("new TypeError('bad')", "got instanceof TypeError && got.message === 'bad'"),
        ("Object.assign(new Error('x'), { name: 'Mine' })", "got.name === 'Error' && got.message === 'x'"),
        ("new Uint8Array([0, 128, 255]).buffer", "got instanceof ArrayBuffer && new Uint8Array(got).join() === '0,128,255'"),
        ("new Uint16Array([1, 2, 3]).subarray(1)", "got instanceof Uint16Array && got.join() === '2,3' && got.byteOffset === 2"),
        ("new DataView(new ArrayBuffer(8), 2, 4)", "got instanceof DataView && got.byteLength === 4 && got.byteOffset === 2"),
        ("[new Blob(['ab'], { type: 'x/y' })]", "got[0] instanceof Blob && got[0].size === 2 && got[0].type === 'x/y'"),
        ("Object.create({ inherited: 1 }, { hidden: { value: 1 }, own: { value: 2, enumerable: true } })", "Object.getOwnPropertyNames(got).join() === 'own' && !('inherited' in got)"),
    ])
    func dataArrivesAsItWas(value: String, check: String) async throws {
        try await open { js in
            js.run(script: "test", code: "postMessage(\(value), '*')")
            try #require(await ScriptedSite.wait({ js.evaluate("arrived") == true }))
            #expect(js.evaluate("(\(check)) ? 'same' : 'different: ' + String(got)") == "same")
        }
    }

    @Test func loopsAndSharedObjectsAreKept() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var one = { name: 'one' }, bytes = new Uint8Array(4), sent = { a: one, b: one, map: new Map([[one, bytes]]), again: bytes.buffer };
                sent.self = sent;
                postMessage(sent, '*');
            """)
            try #require(await ScriptedSite.wait({ js.evaluate("arrived") == true }))
            #expect(js.evaluate("[got.a === got.b, got.self === got, got.map.get(got.a).buffer === got.again, got.a !== one].join()") == "true,true,true,true")
        }
    }

    @Test func veryDeepDataDoesNotOverflow() async throws {
        try await open { js in
            js.run(script: "test", code: "var deep = {}; for (var i = 0; i < 20000; i++) deep = { deep: deep }; postMessage(deep, '*')")
            try #require(await ScriptedSite.wait({ js.evaluate("arrived") == true }))
            #expect(js.evaluate("var depth = 0; while (got.deep) { got = got.deep; depth++; } depth") == 20000)
        }
    }

    @Test(arguments: [
        ("function () {}", "DataCloneError"), ("{ a: [function () {}] }", "DataCloneError"), ("Symbol('x')", "DataCloneError"),
        ("document.body", "DataCloneError"), ("document", "DataCloneError"), ("window", "DataCloneError"), ("new Event('x')", "DataCloneError"),
        ("new WeakMap()", "DataCloneError"), ("Promise.resolve()", "DataCloneError"), ("{ get a() { throw new RangeError('x'); } }", "RangeError"),
    ])
    func whatCannotBeCopiedIsRefusedBeforeItIsSent(value: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate("nameOf(function () { postMessage(\(value), '*'); })") == expected)
        }
    }

    @Test(arguments: [("[{}]", "DataCloneError"), ("[bytes, bytes]", "DataCloneError"), ("[bytes]", "none"), ("[]", "none")])
    func onlyBuffersCanBeHandedOver(transfer: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate("var bytes = new Uint8Array([5, 6]).buffer; nameOf(function () { postMessage({ bytes: bytes }, '*', \(transfer)); })") == expected)
            guard expected == "none" else { return }
            try #require(await ScriptedSite.wait({ js.evaluate("arrived") == true }))
            #expect(js.evaluate("new Uint8Array(got.bytes).join()") == "5,6")
            #expect(js.evaluate("bytes.byteLength === (\(transfer).length && ArrayBuffer.prototype.transfer ? 0 : 2)") == true)
        }
    }

    @Test(arguments: ["''", "'{'", "'[1]'", "'[[\"ref\",5],[]]'", "'[[\"ref\",0],[[\"Function\",\"x\"]]]'", "'[[\"ref\",0],[[\"View\",\"Function\",[\"ref\",0],0,1]]]'"])
    func brokenDataGivesAnErrorEventAndNoData(text: String) async throws {
        try await open { js in
            js.engine.define("send", { (data: String) -> Void in
                js.schedule("message", { js.dispatchMessage(WindowMessage(data: data, origin: .opaque(owner: DocumentID(raw: 1)), source: -1, ports: [])) })
            })
            js.run(script: "test", code: """
                var failed = null;
                addEventListener('messageerror', function (event) { failed = event.data; });
                failed = undefined; send(\(text));
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("failed === null") == true }))
            #expect(js.evaluate("arrived") == false)
        }
    }

    // MARK: - structuredClone

    @Test func structuredCloneCopiesAtOnce() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var one = { when: new Date(5), list: [1, undefined], map: new Map([['k', 1n]]) }; one.self = one;
                var two = structuredClone(one);
                [two !== one, two.self === two, two.when.getTime(), two.list !== one.list && 1 in two.list, two.map.get('k') === 1n, structuredClone('x'),
                 structuredClone(undefined)].join()
            """) == "true,true,5,true,true,x,")
        }
    }

    @Test(arguments: [
        ("structuredClone()", "TypeError"), ("structuredClone(function () {})", "DataCloneError"), ("structuredClone(document.body)", "DataCloneError"),
        ("structuredClone(1, { transfer: [{}] })", "DataCloneError"), ("structuredClone(1, null)", "none"),
    ])
    func structuredCloneRefusesTheSameThingsAsMessages(code: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate("nameOf(function () { \(code); })") == expected)
        }
    }

    private func open(_ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "setUp", code: IframePage.errorName + "; var arrived = false, got; onmessage = function (event) { arrived = true; got = event.data; }")
            try await check(js)
        }
    }
}
