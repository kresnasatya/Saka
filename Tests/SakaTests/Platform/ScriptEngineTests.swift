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

    @Test func thrownErrorsCarryTheirMessageAndLeaveTheEngineUsable() throws {
        #expect(throws: ScriptError(message: "TypeError: broken")) {
            try engine.run("throw new TypeError('broken')")
        }
        #expect(throws: ScriptError.self) { try engine.run("this is not a script") }
        #expect(try text("'still ' + 'works'") == "still works")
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
        #expect(throws: ScriptError(message: "Error: no")) {
            try engine.run("take({ toString: function () { throw new Error('no'); } })")
        }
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
}
