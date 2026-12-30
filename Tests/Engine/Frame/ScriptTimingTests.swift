import Testing

@testable import Engine

@Suite struct ScriptTimingTests {
    // HTML §4.12.1.1 "prepare the script element"
    @Test(arguments: [
        ([:], .inOrder), (["async": ""], .inOrder), (["defer": ""], .inOrder), (["async": "", "defer": ""], .inOrder),
        (["src": "/x.js"], .inOrder), (["src": "/x.js", "defer": ""], .deferred), (["src": "/x.js", "async": ""], .async),
        (["src": "/x.js", "async": "", "defer": ""], .async), (["src": "/x.js", "async": "false"], .async), (["src": "", "defer": "defer"], .deferred),
    ] as [([String: String], ScriptTiming)])
    func theAttributesDecideWhenAScriptRuns(attributes: [String: String], expected: ScriptTiming) {
        #expect(ScriptTiming(attributes) == expected)
    }
}
