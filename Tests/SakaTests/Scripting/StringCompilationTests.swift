import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StringCompilationTests {
    @Test(arguments: [
        "eval('1')", "window.eval('1')", "(0, eval)('1')", "eval('')",
        "Function('return 1')", "new Function('return 1')", "new Function()", "window.Function('return 1')",
        "Function.prototype.constructor('return 1')", "(function () {}).constructor('return 1')",
        "(() => 1).constructor('return 1')", "(class {}).constructor('return 1')", "document.getElementById.constructor('return 1')",
        "(async function () {}).constructor('return 1')", "(function* () {}).constructor('return 1')",
        "(async function* () {}).constructor('return 1')",
        "Object.getPrototypeOf((async function () {}).constructor)('return 1')",
        "Reflect.construct(Function, ['return 1'])", "new (class extends Function {})('return 1')",
    ])
    func everyRouteIsRefused(expression: String) async throws {
        try await open(policy: "script-src 'self'") { tab in
            #expect(Self.outcome(of: expression, in: tab) == "EvalError|true")
        }
    }

    @Test(arguments: [nil, "img-src 'none'", "script-src 'unsafe-eval'", "default-src 'none'; script-src 'unsafe-eval'"] as [String?])
    func bothWorkWhenAllowed(policy: String?) async throws {
        try await open(policy: policy) { tab in
            #expect(tab.rootFrame.js.evaluate("[eval('1 + 1'), new Function('a', 'return a')(3)].join('|')") == "2|3")
        }
    }

    @Test(arguments: ["default-src 'self'", "script-src 'unsafe-eval', script-src 'self'"])
    func otherPoliciesThatRefuse(policy: String) async throws {
        try await open(policy: policy) { tab in
            #expect(Self.outcome(of: "eval('1')", in: tab) == "EvalError|true")
            #expect(Self.outcome(of: "new Function('return 1')", in: tab) == "EvalError|true")
        }
    }

    @Test func ordinaryFunctionsStillWork() async throws {
        try await open(policy: "script-src 'self'") { tab in
            let result: String? = tab.rootFrame.js.evaluate("""
                var plain = function (a) { return a; };
                [
                    plain instanceof Function, (async function () {}) instanceof Function, plain.constructor === Function,
                    Function.prototype === Object.getPrototypeOf(plain), Function.name, eval.name,
                    plain.call(null, 1), plain.bind(null, 2)(), eval(5), eval(plain) === plain, eval()
                ].join('|')
            """)
            #expect(result == "true|true|true|true|Function|eval|1|2|5|true|")
        }
    }

    @Test func aRefusedEvalStillLooksBuiltIn() async throws {
        try await open(policy: "script-src 'self'") { tab in
            #expect(tab.rootFrame.js.evaluate("[eval.toString() === parseInt.toString().replace('parseInt', 'eval'), eval.name, eval.length, 'prototype' in eval].join()") == "true,eval,1,false")
        }
    }

    @Test func thePageCannotUseItBeforeItIsRefused() async throws {
        let page: String = """
            <html><body><script nonce="good">
            try { window.first = eval('1'); } catch (e) { window.first = e.name; }
            window.reached = true;
            </script></body></html>
            """
        try await open(page, policy: "script-src 'nonce-good'") { tab in
            #expect(tab.rootFrame.js.evaluate("[first, reached].join('|')") == "EvalError|true")
        }
    }

    @Test func anAllowedEventHandlerAttributeStillRuns() async throws {
        let page: String = #"<html><body><p id="p" onclick="window.ran = event.type">x</p></body></html>"#
        try await open(page, policy: "script-src 'unsafe-inline'") { tab in
            tab.rootFrame.js.run(script: "click", code: "document.getElementById('p').dispatchEvent(new Event('click'))")
            #expect(tab.rootFrame.js.evaluate("window.ran") == "click")
            #expect(Self.outcome(of: "eval('1')", in: tab) == "EvalError|true")
        }
    }

    @Test func theNextPageIsNotAffected() async throws {
        try await open(policy: "script-src 'self'") { tab in
            let old: JSRuntime = tab.rootFrame.js
            tab.load(WebURL("https://" + tab.url.host + "/next"))
            try #require(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            #expect(tab.rootFrame.js.evaluate("eval('1 + 1')") == 2)
        }
    }

    private static func outcome(of expression: String, in tab: BrowserTab) -> String? {
        tab.rootFrame.js.run(script: "test", code: """
            var outcome;
            try { \(expression); outcome = 'ran'; } catch (e) { outcome = e.name + '|' + (e instanceof EvalError); }
        """)
        return tab.rootFrame.js.evaluate("outcome")
    }

    private func open(
        _ page: String = "<html><body><p>x</p></body></html>", policy: String?, _ check: (BrowserTab) async throws -> Void
    ) async throws {
        let headers: [String: String] = policy.map({ ["content-security-policy": $0] }) ?? [:]
        try await ScriptedSite(files: ["/": page, "/next": "<p>y</p>"], pageHeaders: headers).open(check)
    }
}
