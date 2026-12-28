import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RejectionLogTests {
    @Test(arguments: [
        ("Promise.reject(new Error('no'))", "Error: no"),
        ("new Promise(function () { throw 'thrown'; })", "thrown"),
        ("new Promise(function (resolve) { resolve(Promise.reject('inner')); })", "inner"),
        ("Promise.reject('chained').then(function () {})", "chained"),
        ("Promise.reject('last').finally(function () {})", "last"),
        ("Promise.all([Promise.reject('one of many')])", "one of many"),
        ("(async function () { throw 'async'; })().then(function () {})", "async"),
        ("class Task extends Promise {}; Task.reject('subclass')", "subclass"),
        ("Promise.reject(undefined)", "undefined"),
    ])
    func anUnhandledRejectionIsReportedOnce(code: String, expected: String) async throws {
        #expect(try await messages(code) == expected)
    }

    @Test(arguments: [
        "Promise.reject('x').catch(function () {})",
        "Promise.reject('x').then(null, function () {})",
        "Promise.all([Promise.reject('x')]).catch(function () {})",
        "(async function () { try { await Promise.reject('x'); } catch (error) {} })()",
        "var late = Promise.reject('x'); Promise.resolve().then(function () { late.catch(function () {}); })",
        "Promise.resolve('x').then(function () {})",
    ])
    func aHandledRejectionIsNotReported(code: String) async throws {
        #expect(try await messages(code) == "")
    }

    @Test func promisesStillLookAndWorkTheSame() async throws {
        try await open { js in
            let result: String? = js.evaluate("""
                class Task extends Promise {}
                var kept = Promise.resolve(1);
                var called = 'no';
                try { Promise(function () {}); } catch (error) { called = error.name; }
                [Promise.name, Promise.length, Promise.resolve(kept) === kept, kept.constructor === Promise,
                    (async function () {})() instanceof Promise, Task.resolve(1).then(function () {}) instanceof Task, called].join()
            """)
            #expect(result == "Promise,1,true,true,true,true,TypeError")
        }
    }

    @Test func pagesKeepTheOriginalPromiseByDefault() async throws {
        try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open { tab in
            #expect(tab.rootFrame.js.evaluate("Function.prototype.toString.call(Promise).includes('[native code]')") == true)
        }
    }

    private func messages(_ code: String) async throws -> String? {
        let output: CapturedOutput = CapturedOutput()
        try await ScriptOutput.$write.withValue({ output.add($0) }, operation: {
            try await open { js in
                js.run(script: "test", code: """
                    var done = false;
                    \(code);
                    setTimeout(function () { done = true; }, 5);
                """)
                #expect(await ScriptedSite.wait({ js.evaluate("done") == true }))
            }
        })
        let start: String = "Script promise rejection crashed: "
        return output.lines.compactMap({ (text: String) -> String? in
            text.split(separator: "\n").first.flatMap({ $0.hasPrefix(start) ? String($0.dropFirst(start.count)) : nil })
        }).joined(separator: "/")
    }

    private func open(_ check: (JSRuntime) async throws -> Void) async throws {
        try await RejectionLog.$isEnabled.withValue(true, operation: {
            try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open { tab in
                try await check(tab.rootFrame.js)
            }
        })
    }
}
