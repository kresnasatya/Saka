import Foundation
import Testing

@testable import Engine

@Suite struct ScriptEngineTests {
    private let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine()

    private func text(_ code: String) throws -> String {
        return try engine.evaluate(code)
    }

    @Test func resultsAreReadAsTheRequestedType() throws {
        let number: Int = try engine.evaluate("1 + 2")
        let flag: Bool = try engine.evaluate("'x'")
        #expect(number == 3)
        #expect(flag)
        #expect(try text("'caf\u{e9} \u{1F44D}'") == "caf\u{e9} \u{1F44D}")
        #expect(try text("undefined") == "undefined")
    }

    private func failure(_ code: String, source: String? = nil) -> ScriptError? {
        return #expect(throws: ScriptError.self) { try engine.run(code, source: source) }
    }

    @Test func thrownErrorsCarryTheirMessageAndLeaveTheEngineUsable() throws {
        #expect(failure("throw new TypeError('broken')")?.message == "TypeError: broken")
        #expect(failure("this is not a script") != nil)
        #expect(try text("'still ' + 'works'") == "still works")
    }

    @Test func anErrorSaysWhichScriptAndLineItCameFrom() throws {
        try engine.run("function broken() {\n  null.x;\n}", source: "https://a.test/a.js")
        let stack: String = try #require(failure("\nbroken()", source: "https://a.test/b.js")?.stack)
        let calls: [Substring] = stack.split(separator: "\n")

        #expect(calls.count == 2)
        #expect(calls.first?.hasPrefix("broken@https://a.test/a.js:2:") == true)
        #expect(calls.last?.contains("@https://a.test/b.js:2:") == true)
    }

    @Test func aScriptThatCannotBeReadSaysWhere() {
        #expect(failure("var a = 1;\nvar b = ;", source: "https://a.test/a.js")?.stack == "https://a.test/a.js:2")
    }

    @Test(arguments: [
        "throw 'text'", "throw null", "throw undefined", "throw { stack: 5 }", "throw { get stack() { throw 1; } }",
        "throw Object.create(null)",
    ])
    func aThrownValueWithoutAStackIsStillReported(code: String) throws {
        let error: ScriptError = try #require(failure(code, source: "https://a.test/a.js"))
        #expect(error.stack == nil)
        #expect(!error.message.isEmpty)
        #expect(try text("'still works'") == "still works")
    }

    @Test(arguments: [
        ("undefined", "undefined"), ("null", "null"), ("1.5", "1.5"), ("'5'", "5"), ("({})", "[object Object]"),
        ("'a\\0b'", "a\0b"),
    ])
    func textArgumentsFollowJavaScriptConversion(argument: String, expected: String) throws {
        engine.define("echo", { (value: String) -> String in value })
        #expect(try text("echo(\(argument))") == expected)
    }

    @Test(arguments: [
        ("", 0), ("NaN", 0), ("null", 0), ("1.9", 1), ("-1.9", -1), ("'5'", 5), ("Infinity", Int.max),
        ("-Infinity", Int.min), ("1e30", Int.max),
    ])
    func wholeNumberArgumentsAreCutOffAndNeverTrap(argument: String, expected: Int) {
        var received: Int? = nil
        engine.define("take", { (value: Int) -> Void in received = value })
        #expect(throws: Never.self) { try engine.run("take(\(argument))") }
        #expect(received == expected)
    }

    @Test func missingOptionalTextIsNil() throws {
        engine.define("body", { (value: String?) -> String in value ?? "none" })
        #expect(try text("[body(), body(undefined), body(null), body(''), body('x')].join('|')") == "none|none|none||x")
    }

    @Test func numberListsConvertEveryItem() throws {
        engine.define("list", { (values: [Double]) -> String in values.map({ "\($0)" }).joined(separator: ",") })
        engine.define("whole", { (values: [Int]) -> Int in values.reduce(0, +) })
        #expect(try text("list([1, '2.5', null, undefined])") == "1.0,2.5,0.0,nan")
        #expect(try text("list([]) + list(null) + list()") == "")
        #expect(try text("String(whole([1, '2', 3.9]))") == "6")
    }

    @Test func resultsBecomeJavaScriptValues() throws {
        engine.define("nothing", { () -> Void in })
        engine.define("flag", { () -> Bool in true })
        engine.define("count", { () -> Int in 7 })
        engine.define("list", { () -> [Int] in [1, 2] })
        engine.define("ids", { () -> [String: Int] in ["a": 1] })
        engine.define("parts", { () -> [String: String] in ["href": "x"] })
        #expect(try text("typeof nothing()") == "undefined")
        #expect(try text("typeof flag() + flag()") == "booleantrue")
        #expect(try text("String(count() + 1)") == "8")
        #expect(try text("Array.isArray(list()) + list().map(function (x) { return x + 1; }).join()") == "true2,3")
        #expect(try text("JSON.stringify([ids(), parts()])") == #"[{"a":1},{"href":"x"}]"#)
        #expect(try text("String(ids().missing)") == "undefined")
    }

    @Test func argumentThatThrowsStopsTheCall() throws {
        var calls: Int = 0
        engine.define("take", { (_: String) -> Void in calls += 1 })
        #expect(failure("take({ toString: function () { throw new Error('no'); } })")?.message == "Error: no")
        #expect(calls == 0)
    }

    @Test func functionsCanRunScriptsThemselves() throws {
        engine.define("nested", { [engine] () -> String in
            try? engine.run("throw new Error('inner')")
            return (try? engine.evaluate("'inner'")) ?? "failed"
        })
        #expect(try text("nested() + ' outer'") == "inner outer")
    }

    @Test func globalsAreVisibleToScripts() throws {
        engine.setGlobal("__type", .string("click"))
        engine.setGlobal("__handle", .number(4))
        #expect(try text("__type + __handle") == "click4")
    }

    // MARK: - Private scope

    private func openScope(_ source: String) throws {
        let scope: ScriptScope = ScriptScope(source: source)
        scope.define("_double", { (value: Int) -> Int in value * 2 })
        scope.define("_name", { () -> String in "native" })
        try engine.openScope(scope)
    }

    @Test func aScopeHidesItsFunctionsAndVariables() throws {
        try openScope("var secret = _name(); this.shown = function () { return secret + _double(4); }; return {};")
        #expect(try text("shown() + typeof _name + typeof _double + typeof secret") == "native8undefinedundefinedundefined")
        #expect(try text("Object.getOwnPropertyNames(globalThis).filter(function (name) { return name[0] === '_'; }).length") == "0")
    }

    @Test func theEngineCallsWhatAScopeGivesBack() throws {
        try openScope("return { join: function (a, b, c) { return [a, b.x, c.length, this.end].join(); }, end: 'end', list: function () { return [1, 2]; } };")
        let joined: String = try engine.call("join", [.string("a"), .object(["x": .number(5)]), .numbers([1, 2, 3])])
        let list: [Int] = try engine.call("list")
        #expect(joined == "a,5,3,end")
        #expect(list == [1, 2])
    }

    @Test func aCallThatThrowsIsReportedAndOneThatIsMissingToo() throws {
        try openScope("return { fail: function () { throw new TypeError('broken'); }, text: 'text' };")
        let error: ScriptError? = #expect(throws: ScriptError.self) { try engine.call("fail") }
        #expect(error?.message == "TypeError: broken")
        #expect(error?.stack?.contains("fail@") == true)
        #expect(throws: ScriptError.self) { try engine.call("text") }
        #expect(throws: ScriptError.self) { try engine.call("missing") }
        #expect(try text("'still works'") == "still works")
    }

    @Test func aCallBeforeTheScopeAndABrokenScopeAreErrors() throws {
        #expect(throws: ScriptError.self) { try engine.call("early") }
        #expect(throws: ScriptError.self) { try engine.openScope(ScriptScope(source: "this is not a script")) }
        #expect(throws: ScriptError.self) { try engine.openScope(ScriptScope(source: "throw new Error('no')")) }
        #expect(try text("'still works'") == "still works")
    }

    @Test func aCallRunsThePromisesItLeaves() throws {
        try openScope("return { later: function () { Promise.resolve().then(function () { globalThis.done = 'done'; }); } };")
        try engine.call("later")
        #expect(try text("done") == "done")
    }

    // MARK: - Related engines

    private func makeOther() throws -> any ScriptEngine {
        let other: any ScriptEngine = engine.makeRelated()
        try other.openScope(ScriptScope(source: "return { global: this };"))
        return other
    }

    @Test func relatedEnginesHaveTheirOwnGlobalsAndCanShareObjects() throws {
        let other: any ScriptEngine = try makeOther()
        engine.define("other", { (_: Int) -> ScriptValue in .scope(of: other) })
        try other.run("var mine = { n: 7 }")
        #expect(try text("typeof mine + other(0).global.mine.n + (other(0) === other(0)) + (other(0).global.Array !== Array)") == "undefined7truetrue")
        try engine.run("other(0).global.mine.n = 8")
        let changed: Int = try other.evaluate("mine.n")
        #expect(changed == 8)
    }

    @Test func aGlobalOfAnUnrelatedOrMissingEngineIsNeverPassed() throws {
        let stranger: any ScriptEngine = PlatformServices.backend.makeScriptEngine()
        try stranger.openScope(ScriptScope(source: "return { global: this };"))
        let unopened: any ScriptEngine = engine.makeRelated()
        engine.define("stranger", { (_: Int) -> ScriptValue in .scope(of: stranger) })
        engine.define("missing", { (_: Int) -> ScriptValue in .scope(of: unopened) })
        #expect(try text("typeof stranger(0) + typeof missing(0)") == "undefinedundefined")
    }

    @Test func objectsOutliveTheRelatedEngineTheyCameFrom() throws {
        var other: (any ScriptEngine)? = try makeOther()
        try other?.run("var kept = { list: [1, 2], add: function (x) { return x + this.list.length; } }")
        engine.define("other", { (_: Int) -> ScriptValue in other.map({ .scope(of: $0) }) ?? .undefined })
        try engine.run("var kept = other(0).global.kept")
        other = nil
        try engine.run("for (var i = 0, junk = []; i < 200000; i++) junk.push({ i: i })")
        #expect(try text("typeof other(0) + kept.add(5)") == "undefined7")
    }

    @Test func functionsAreReleasedWithTheEngine() {
        final class Token {}
        weak var released: Token?
        do {
            let token: Token = Token()
            released = token
            let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine()
            engine.define("hold", { () -> Bool in token === token })
        }
        #expect(released == nil)
    }

    @Test func aScopeIsReleasedWithTheEngine() throws {
        final class Token {}
        weak var released: Token?
        do {
            let token: Token = Token()
            released = token
            let scope: ScriptScope = ScriptScope(source: "return { hold: hold };")
            scope.define("hold", { () -> Bool in token === token })
            let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine()
            try engine.openScope(scope)
            try engine.call("hold")
        }
        #expect(released == nil)
    }
}
