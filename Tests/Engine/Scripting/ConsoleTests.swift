import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ConsoleTests {
    @Test(arguments: [
        ("console.log('a', 1, null, undefined)", "a 1 null undefined"),
        ("console.warn('Unable to set theme', new Error('no'))", "[warn] Unable to set theme Error: no"),
        ("console.error('bad', 2)", "[error] bad 2"),
        ("console.log(); console.warn(); console.error()", ""),
        ("var warn = console.warn; warn('detached')", "[warn] detached"),
    ])
    func printsEveryArgument(code: String, expected: String) {
        #expect(printed(code) == expected)
    }

    @Test(arguments: [
        ("console.debug('a', 1); console.info('b'); console.debug(); console.info()", "[debug] a 1/[info] b"),
        ("console.debug(new Error())", "[debug] Error"),
        ("console.dir({ a: 1 }, { depth: 1 }); console.dirxml('a', 'b'); console.table([1, 2]); console.table()", "[object Object]/a b/1,2"),
        ("console.assert(true, 'no'); console.assert(1)", ""),
        ("console.assert(); console.assert(false, 'a', 'b'); console.assert(0, 5)", "[error] Assertion failed/[error] Assertion failed: a b/[error] Assertion failed 5"),
        ("console.count(); console.count('a'); console.count(undefined); console.countReset(); console.count()", "[info] default: 1/[info] a: 1/[info] default: 2/[info] default: 1"),
        ("console.countReset('x'); console.count('__proto__')", "[warn] There is no count for 'x'/[info] __proto__: 1"),
        ("console.group('g', 1); console.log('in'); console.groupCollapsed(); console.warn('deep'); console.groupEnd(); console.log('in'); console.groupEnd(); console.groupEnd(); console.log('out')",
            "g 1/  in/  console.groupCollapsed/    [warn] deep/  in/out"),
        ("console.group('g'); console.log('a\\nb'); console.clear(); console.log('c')", "g/  a\n  b/c"),
        ("console.timeLog('x'); console.timeEnd('x'); console.time('x'); console.time('x')", "[warn] There is no timer 'x'/[warn] There is no timer 'x'/[warn] The timer 'x' already runs"),
    ])
    func theOtherMethodsPrint(code: String, expected: String) {
        #expect(printed(code) == expected)
    }

    @Test(arguments: ["log", "debug", "info", "warn", "error", "dir", "dirxml", "table", "trace", "group", "groupCollapsed"])
    func printingRunsNoCodeOfThePage(method: String) {
        #expect(printed("""
            var ran = [];
            function trap(name) { return function () { ran.push(name); return 'x'; }; }
            var getters = {}, error = new Error('m'), list = [1], made = function () {};
            ['toString', 'valueOf', 'constructor', 'name', 'message', 'stack', 'length', 'id', Symbol.toPrimitive, Symbol.toStringTag].forEach(function (name) {
              Object.defineProperty(getters, name, { get: trap(String(name)) });
              if (name !== 'stack') Object.defineProperty(error, name, { get: trap('error ' + String(name)) });
              if (name !== 'length') Object.defineProperty(list, name, { get: trap('list ' + String(name)) });
              Object.defineProperty(made, name, { configurable: true, get: trap('function ' + String(name)) });
            });
            Object.defineProperty(list, 1, { enumerable: true, get: trap('item') });
            class Loud { toString() { ran.push('class'); return 'x'; } get [Symbol.toStringTag]() { ran.push('tag'); return 'x'; } }
            var link = document.createElement('a'); link.toString = trap('link');
            [getters, error, list, made, new Loud(), link, [new Loud()], Object.create(getters)].forEach(function (value) { console.\(method)(value); });
            for (var i = 0; i < 9; i++) console.groupEnd();
            console.log('ran:' + ran.join());
        """)?.hasSuffix("/ran:") == true)
    }

    @Test(arguments: ["log", "debug", "info", "warn", "error", "dir", "dirxml", "table", "trace", "group", "groupCollapsed"])
    func printingDoesNotTouchAProxy(method: String) {
        #expect(printed("""
            var ran = [], traps = new Proxy({}, { get: function (_, name) { return function () { ran.push(name); return Reflect[name].apply(null, arguments); }; } });
            function proxy(target) { return new Proxy(target, traps); }
            var gone = Proxy.revocable([], traps); gone.revoke();
            class Mine {} Object.setPrototypeOf(Mine.prototype, proxy({}));
            var named = Object.create({ constructor: proxy(function () {}) });
            [proxy({}), proxy([1]), proxy(new Error('m')), proxy(function () {}), Proxy.revocable({}, traps).proxy, gone.proxy, [proxy({})], Object.create(proxy({})), Object.create(proxy(new Error('m'))), new Mine(), named,
              Reflect.construct(Proxy, [{}, traps])].forEach(function (value) { console.\(method)(value); });
            for (var i = 0; i < 12; i++) console.groupEnd();
            console.log('ran:' + ran.join());
        """)?.hasSuffix("/ran:") == true)
    }

    @Test(arguments: [
        ("({})", "[object Object]"), ("new Proxy({}, {})", "[object Proxy]"), ("[new Proxy([1], {})]", "[object Proxy]"), ("document.querySelectorAll('p')", "[object NodeList]"),
        ("document.body.classList", "[object DOMTokenList]"), ("Object.create(null)", "[object Object]"), ("new (class Mine { toString() { return 'x'; } })()", "[object Mine]"), ("document.body", "[object HTMLBodyElement]"),
        ("new URL('https://a.example/')", "[object URL]"), ("new Map()", "[object Map]"), ("function named(a) {}", "function named(a) {}"),
        ("[1, 'a', null, undefined, [2, {}]]", "1,a,,,2,[object Object]"), ("(function () { var a = [1]; a.push(a); return a; })()", "1,"),
        ("new TypeError('m')", "TypeError: m"), ("new Error()", "Error"), ("new (class Mine extends Error { get name() { return 'x'; } })('m')", "Error: m"),
        ("Object.assign(new Error('m'), { name: 'Own' })", "Own: m"), ("Object.assign(new Error('m'), { name: '' })", "m"), ("Object.assign(new Error('m'), { message: {} })", "Error"),
        ("Symbol('s')", "Symbol(s)"), ("10n", "10"), ("-0", "0"),
    ])
    func aValueIsPrintedAs(code: String, expected: String) {
        #expect(printed("console.log(\(code))") == expected)
    }

    @Test func timersPrintTheTimeSinceTheirStart() throws {
        let lines: String = try #require(printed("console.time(); console.timeLog(undefined, 'a', 2); console.timeEnd(); console.timeEnd()"))
        #expect(lines.wholeMatch(of: /default: [\d.]+ ms a 2\/\[info\] default: [\d.]+ ms\/\[warn\] There is no timer 'default'/) != nil, "\(lines)")
    }

    @Test func traceShowsWhereItWasCalled() throws {
        let lines: String = try #require(printed("function outer() { console.trace('here', 1); } outer(); console.trace()"))
        #expect(lines.hasPrefix("[trace] here 1\nouter@"), "\(lines)")
        #expect(lines.contains("/[trace] \n") || lines.contains("/[trace]\n"), "\(lines)")
    }

    @Test func itIsANamespaceObject() {
        #expect(printed("""
            var between = Object.getPrototypeOf(console);
            console.log(Object.prototype.toString.call(console), Object.getPrototypeOf(between) === Object.prototype, Object.getOwnPropertyNames(between).length, console.debug.name, console.assert.length);
            console.log(Object.keys(console).sort().join());
        """) == "[object console] true 0 debug 0/assert,clear,count,countReset,debug,dir,dirxml,error,group,groupCollapsed,groupEnd,info,log,table,time,timeEnd,timeLog,trace,warn")
    }

    @Test func aValueWithoutTextDoesNotStopThePage() {
        #expect(printed("""
            console.error(Object.create(null), Symbol('s'), { toString: function () { throw new Error('no'); } });
            console.log('after');
        """) == "[error] [object Object] Symbol(s) [object Object]/after")
    }

    private func printed(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let output: CapturedOutput = CapturedOutput()
        ScriptOutput.$write.withValue({ output.add($0) }, operation: { JSRuntime(frame: page.frame).run(script: "console", code: code) })
        return output.lines.joined(separator: "/")
    }
}
