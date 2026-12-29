import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ErrorStackTests {
    private static let page: String = "a.example/p.js"

    private static let names: String = """
        function names(error) { return String(error.stack).split('\\n').map(function (call) { return (call.split('@')[0] || '-') + (/\\[native code\\]$/.test(call) ? '!' : ''); }).join(); }
        function caught(work) { try { work(); return 'none'; } catch (error) { return error; } }
        """

    // MARK: - Errors made by scripts

    @Test(arguments: [
        ("function mine() { return names(new Error('x')); } mine()", "mine,eval code,eval!,global code"),
        ("function mine() { return names(TypeError('x')); } mine()", "mine,eval code,eval!,global code"),
        ("var out; document.body.addEventListener('x', function mine() { out = names(new Error()); }); document.body.dispatchEvent(new Event('x')); out", "mine,dispatchEvent!,eval code,eval!,global code"),
        ("var out; [1].forEach(function mine() { out = names(new Error()); }); out", "mine,forEach!,eval code,eval!,global code"),
        ("function mine() { document.body.appendChild(5); } names(caught(mine))", "appendChild!,mine,caught,eval code,eval!,global code"),
        ("function mine() { [5].forEach(document.body.appendChild, document.body); } names(caught(mine))", "appendChild!,forEach!,mine,caught,eval code,eval!,global code"),
        ("class Mine extends Error {} names(new Mine())", "Mine,eval code,eval!,global code"),
        ("function mine() { var o = {}; Error.captureStackTrace(o); return names(o); } mine()", "mine,eval code,eval!,global code"),
        ("function outer() { return mine(); } function mine() { var o = {}; Error.captureStackTrace(o, mine); return names(o); } outer()", "outer,eval code,eval!,global code"),
        ("function mine() { return names(new AggregateError([], 'x')); } mine()", "mine,eval code,eval!,global code"),
    ])
    func onlyCallsOfThePageAndNamesItCalledAreShown(code: String, expected: String) {
        #expect(Self.evaluate("(0, eval)(__code)", code) == expected)
    }

    @Test(arguments: [
        ("Error.stackTraceLimit", "100"), ("Error.stackTraceLimit = 2; function a() { return b(); } function b() { return names(new Error()); } a()", "b,a"),
        ("Error.stackTraceLimit = 1; function mine() { null.x; } names(caught(mine))", "mine"), ("Error.stackTraceLimit = 0; String(new Error().stack)", "undefined"),
    ])
    func thePageLimitsTheLength(code: String, expected: String) {
        #expect(Self.evaluate("(0, eval)(__code)", code) == expected)
    }

    // MARK: - Errors made by the engine

    @Test func noPrivateNameIsShownAnywhere() async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": """
            <html><body><p id="p">x</p><script>
            var stacks = {};
            function note(kind) { return function () { try { null.x; } catch (error) { stacks[kind] = error.stack; } stacks[kind + '2'] = new Error().stack; }; }
            addEventListener('load', note('load')); document.body.onclick = note('handler'); document.body.click(); document.body.addEventListener('y', { handleEvent: note('object') }); document.body.dispatchEvent(new Event('y'));
            setTimeout(note('timer'), 0); requestAnimationFrame(note('frame')); queueMicrotask(note('microtask')); new MutationObserver(note('mutation')).observe(document.body, { attributes: true }); document.body.id = 'b';
            new ResizeObserver(note('resize')).observe(p); new IntersectionObserver(note('intersection')).observe(p); addEventListener('message', note('message')); postMessage('x', '*');
            fetch('/f').then(note('fetch')); var r = new XMLHttpRequest(); r.onload = note('request'); r.open('GET', '/f'); r.send();
            new Worker('/w.js').onmessage = function (event) { stacks.worker = event.data[0]; stacks.worker2 = event.data[1]; };
            </script></body></html>
            """, "/f": "f", "/w.js": "setTimeout(function () { var found; try { null.x; } catch (error) { found = error.stack; } postMessage([found, new Error().stack]); }, 0)"])
        try await site.open { tab in
            let js: JSRuntime = tab.rootFrame.js
            let count: String = "Object.keys(stacks).length"
            #expect(await ScriptedSite.wait({
                tab.rootFrame.render()
                tab.runAnimationFrame()
                return js.evaluate(count) == 26
            }))
            #expect(js.evaluate("Object.keys(stacks).filter(function (kind) { return /__|dispatchWorker/.test(stacks[kind]); }).join()") == "")
            #expect(js.evaluate("Object.keys(stacks).filter(function (kind) { return /2$/.test(kind) && /\\[native code\\]:|^@$/m.test(stacks[kind]); }).join()") == "")
        }
    }

    // MARK: - Places

    @Test func thePlaceIsWhereThePageMadeTheError() {
        #expect(Self.place("var e =\n new Error('x');") == "2,11,https://\(Self.page)")
        #expect(Self.place("var e = caught(function () {\n document.body.appendChild(5); });") == "2,27,https://\(Self.page)")
    }

    @Test func anErrorKeepsItsShape() {
        #expect(Self.evaluate("""
            var e = new RangeError('m', { cause: 5 }), p = Object.getOwnPropertyDescriptor(e, 'stack'), native = caught(function () { null.x; });
            [Object.getOwnPropertyNames(e), typeof p.value, p.writable, p.enumerable, p.configurable, e.cause, e instanceof RangeError, e instanceof Error, e.constructor === RangeError, Object.keys(e).length,
             native instanceof TypeError, native.constructor === TypeError, Object.getPrototypeOf(TypeError) === Error, Error.name, Error.length, TypeError.length, AggregateError.length, Error.toString(), RangeError.prototype === Object.getPrototypeOf(e),
             Object.prototype.toString.call(e), Error.isError(e)].join('|')
        """, "") == "message,cause,line,column,sourceURL,stack|string|true|false|true|5|true|true|true|0|true|true|true|Error|1|1|2|function Error() {\n    [native code]\n}|true|[object Error]|true")
    }

    // ECMAScript §10.1.14: the prototype comes from "new.target", unless it is not an object.
    @Test(arguments: [
        ("class Mine extends TypeError { constructor() { super('m'); this.own = 1; } } var e = new Mine(); [e instanceof Mine, e instanceof TypeError, e.constructor === Mine, e.own, e.message].join()", "true,true,true,1,m"),
        ("var e = Reflect.construct(RangeError, ['m'], Array); [e instanceof RangeError, e instanceof Array, Array.isArray(e), Error.isError(e), e.message].join()", "false,true,false,true,m"),
        ("function Odd() {} Odd.prototype = 5; var e = Reflect.construct(RangeError, ['m'], Odd); [Object.getPrototypeOf(e) === RangeError.prototype, e.message].join()", "true,m"),
    ])
    func anErrorHasThePrototypeOfItsClass(code: String, expected: String) {
        #expect(Self.evaluate(code, "") == expected)
    }

    @Test func aPageCannotSeeTheWholeStackOnItsWay() {
        #expect(Self.evaluate("""
            var seen = []; function look(value) { if (String(value).indexOf('[native code]:') !== -1) seen.push(1); }
            ['indexOf', 'lastIndexOf', 'slice', 'split', 'substring', 'charCodeAt', 'startsWith', 'endsWith', 'replace'].forEach(function (name) { var old = String.prototype[name]; String.prototype[name] = function () { if (seen !== null) { var kept = seen; seen = null; look2(kept, this); seen = kept; } return Reflect.apply(old, this, arguments); }; });
            function look2(list, text) { if (/native code.:/.exec('' + text)) list.push(1); }
            var old = Object.defineProperty; Object.defineProperty = function (o, n, d) { if (d && /native code.:/.exec('' + d.value)) seen.push(1); return old(o, n, d); };
            Object.defineProperty(Error.prototype, 'stack', { configurable: true, set: function (v) { look(v); } });
            caught(function () { document.body.appendChild(5); }); new Error('x'); seen.length
        """, "") == "0")
    }

    @Test func noPublicFunctionTellsThatItsNameIsHidden() {
        #expect(Self.evaluate("""
            (function () { var seen = new Set(), found = [];
              (function look(o, path) { if (Object(o) !== o || seen.has(o)) return; seen.add(o); if (Object.prototype.hasOwnProperty.call(o, 'displayName')) found.push(path);
                Reflect.ownKeys(o).forEach(function (k) { var p = Object.getOwnPropertyDescriptor(o, k); if (p) { look(p.value, path + '.' + String(k)); look(p.get, path + '.' + String(k)); look(p.set, path + '.' + String(k)); } }); look(Object.getPrototypeOf(o), path + '^');
              })(globalThis, ''); return found.join(); })()
        """, "") == "")
    }

    // MARK: - Helpers

    private static func place(_ script: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "names", code: names)
            js.run(script: "test", code: script, source: "https://\(Self.page)")
            return js.evaluate("[e.line, e.column, e.sourceURL].join()")
        })
    }

    private static func evaluate(_ script: String, _ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "https://\(Self.page)", code: names)
            js.engine.setGlobal("__code", .string(code))
            js.engine.setGlobal("__script", .string(script))
            guard let value: ScriptValue = try? js.engine.evaluate("String(\(script.contains(";") ? "(0, eval)(__script)" : script))", as: .string, source: "https://\(Self.page)"), case .string(let text) = value else { return nil }
            return text
        })
    }
}
