import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DOMExceptionTests {
    private static let caught: String = "function caught(work) { try { work(); } catch (error) { return error; } }"

    // MARK: - Made by a page

    // Web IDL §4.4
    @Test(arguments: [
        ("new DOMException()", "Error||0"), ("new DOMException('m')", "Error|m|0"), ("new DOMException('m', 'NotFoundError')", "NotFoundError|m|8"),
        ("new DOMException(undefined, undefined)", "Error||0"), ("new DOMException(null, 5)", "5|null|0"), ("new DOMException('m', 'Mine')", "Mine|m|0"),
        ("new DOMException('m', 'toString')", "toString|m|0"), ("new DOMException('m', '__proto__')", "__proto__|m|0"),
    ])
    func aPageCanMakeOne(code: String, expected: String) {
        #expect(evaluate("var e = \(code); [e.name, e.message, e.code].join('|')") == expected)
    }

    // Web IDL §2.8.1
    @Test(arguments: [
        ("IndexSizeError", 1), ("HierarchyRequestError", 3), ("WrongDocumentError", 4), ("InvalidCharacterError", 5), ("NoModificationAllowedError", 7), ("NotFoundError", 8), ("NotSupportedError", 9),
        ("InUseAttributeError", 10), ("InvalidStateError", 11), ("SyntaxError", 12), ("InvalidModificationError", 13), ("NamespaceError", 14), ("InvalidAccessError", 15), ("TypeMismatchError", 17),
        ("SecurityError", 18), ("NetworkError", 19), ("AbortError", 20), ("URLMismatchError", 21), ("QuotaExceededError", 22), ("TimeoutError", 23), ("InvalidNodeTypeError", 24), ("DataCloneError", 25),
        ("EncodingError", 0), ("OperationError", 0), ("NotAllowedError", 0),
    ])
    func aNameHasItsOldNumber(name: String, code: Int) {
        #expect(evaluate("String(new DOMException('', '\(name)').code)") == String(code))
    }

    @Test func theOldNumbersHaveNames() {
        #expect(evaluate("""
            var names = Object.keys(DOMException), one = Object.getOwnPropertyDescriptor(DOMException, 'INDEX_SIZE_ERR');
            [names.length, names[0], names[24], names.every(function (name, index) { return DOMException[name] === index + 1 && DOMException.prototype[name] === index + 1; }),
             one.writable, one.enumerable, one.configurable].join()
        """) == "25,INDEX_SIZE_ERR,DATA_CLONE_ERR,true,false,true,false")
    }

    // Web IDL §3.14.1
    @Test func itIsAnErrorButNotAClassOfErrors() {
        #expect(evaluate("""
            var e = new DOMException('m', 'AbortError');
            [e instanceof DOMException, e instanceof Error, Object.getPrototypeOf(DOMException.prototype) === Error.prototype, Object.getPrototypeOf(DOMException) === Function.prototype,
             e.constructor === DOMException, DOMException.length, String(e), Object.prototype.toString.call(e), Error.isError(e), Object.keys(e).length, 'message' in Object.getOwnPropertyDescriptors(e)].join()
        """) == "true,true,true,true,true,0,AbortError: m,[object DOMException],true,0,false")
    }

    @Test(arguments: ["DOMException('m')", "DOMException.prototype.name", "DOMException.prototype.code", "Object.create(DOMException.prototype).message", "new DOMException(Symbol('s'))"])
    func whatIsNoExceptionIsRefused(code: String) {
        #expect(evaluate("caught(function () { \(code); }).constructor === TypeError ? 'TypeError' : 'other'") == "TypeError")
    }

    @Test func itsPartsCannotBeChanged() {
        #expect(evaluate("var e = new DOMException('m', 'AbortError'); e.name = 'x'; e.message = 'x'; e.code = 1; [e.name, e.message, e.code].join()") == "AbortError,m,20")
    }

    @Test func aClassOfThePageCanExtendIt() {
        #expect(evaluate("class Mine extends DOMException { constructor() { super('m', 'AbortError'); this.own = 1; } } var e = new Mine(); [e instanceof Mine, e instanceof DOMException, e.constructor === Mine, e.name, e.code, e.own].join()")
            == "true,true,true,AbortError,20,1")
    }

    // MARK: - Stack

    @Test func theStackShowsOnlyThePage() {
        #expect(evaluate("function mine() { return new DOMException('m'); } var e = mine(); [e.stack.split('@')[0], /DOMException|__/.test(e.stack)].join()") == "mine,false")
        #expect(evaluate("function mine() { document.body.removeChild(document); } var e = caught(mine); [e.stack.split('@')[0], /__/.test(e.stack)].join()") == "removeChild,false")
    }

    @Test func thePlaceIsWhereThePageMadeIt() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "test", code: "var e =\n new DOMException('m');", source: "https://a.example/p.js")
            #expect(js.evaluate("[e.line, typeof e.column, e.sourceURL].join()") == "2,number,https://a.example/p.js")
        })
    }

    // MARK: - Thrown by Saka

    @Test(arguments: [
        ("document.body.removeChild(document.createElement('p'))", "NotFoundError,8"), ("document.createElementNS(null, 'a b')", "InvalidCharacterError,5"), ("atob('*')", "InvalidCharacterError,5"),
        ("document.body.classList.add('')", "SyntaxError,12"), ("structuredClone(function () {})", "DataCloneError,25"), ("crypto.getRandomValues(new Uint8Array(65537))", "QuotaExceededError,22"),
        ("var c = new AbortController(); c.abort(); throw c.signal.reason", "AbortError,20"),
    ])
    func whatSakaThrowsIsOneToo(code: String, expected: String) {
        #expect(evaluate("var e = caught(function () { \(code); }); [e instanceof DOMException, e.name, e.code].join()") == "true,\(expected)")
    }

    @Test(arguments: ["undefined", "function () {}"])
    func aPageThatReplacesTheClassStillGetsTheErrors(value: String) {
        #expect(evaluate("var Own = DOMException; window.DOMException = \(value); var e = caught(function () { atob('*'); }); [e instanceof Own, e.name, new Own('m').message].join()") == "true,InvalidCharacterError,m")
    }

    // MARK: - Elsewhere

    // Web IDL §4.4: it can be copied.
    @Test func aCopyIsOneToo() {
        #expect(evaluate("var e = structuredClone([new DOMException('m', 'AbortError')])[0]; [e instanceof DOMException, e.name, e.message, e.code].join()") == "true,AbortError,m,20")
    }

    @Test func theConsoleShowsNameAndMessageWithoutCodeOfThePage() {
        let output: CapturedOutput = CapturedOutput()
        ScriptOutput.$write.withValue({ output.add($0) }, operation: {
            _ = evaluate("""
                var ran = 0; ['name', 'message'].forEach(function (name) { Object.defineProperty(DOMException.prototype, name, { get: function () { ran += 1; return 'x'; } }); });
                console.log(new DOMException('m', 'AbortError')); console.log(new DOMException()); console.log(ran);
            """)
        })
        #expect(output.lines == ["AbortError: m", "Error", "0"])
    }

    @Test func aWorkerHasItToo() async throws {
        let site: ScriptedSite = ScriptedSite(files: [
            "/": "<script>var got; new Worker('/w.js').onmessage = function (event) { got = event.data; };</script>",
            "/w.js": "try { atob('*'); } catch (error) { postMessage([error instanceof DOMException, error.name, error.code].join()); }",
        ])
        try await site.open { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("got") == "true,InvalidCharacterError,5" }))
        }
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "caught", code: Self.caught)
            return js.evaluate(code)
        })
    }
}
