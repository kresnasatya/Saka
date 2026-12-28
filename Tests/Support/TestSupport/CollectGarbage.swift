import Testing

@testable import Engine

// MARK: - Collect garbage

@MainActor
func collectGarbage(_ js: JSRuntime, sourceLocation: SourceLocation = #_sourceLocation) {
    js.run(script: "garbage", code: "var __unused = Array.from({ length: 10 }, function () { return new WeakRef({}); });")
    for _ in 0..<500 {
        js.run(script: "garbage", code: "(function () { for (var i = 0, junk = []; i < 30000; i++) junk.push({ i: i }); })();")
        if js.evaluate("__unused.some(function (reference) { return !reference.deref(); })") == true { return }
    }
    Issue.record("the garbage was never collected", sourceLocation: sourceLocation)
}
