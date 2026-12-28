import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptErrorReportTests {
    @Test func theStackFollowsTheMessage() {
        let error: ScriptError = ScriptError(message: "TypeError: no", stack: "f@https://a.test/a.js:1:2\nglobal code@https://a.test/a.js:3:4")
        #expect(ScriptErrorReport(script: "setTimeout", error: error).text == """
            Script setTimeout crashed: TypeError: no
                at f@https://a.test/a.js:1:2
                at global code@https://a.test/a.js:3:4
            """)
    }

    @Test func withoutAStackOnlyTheMessageIsPrinted() {
        #expect(ScriptErrorReport(script: "inline", error: ScriptError(message: "text", stack: nil)).text == "Script inline crashed: text")
    }

    @Test func aRunawayStackIsCutOff() {
        let stack: String = Array(repeating: "deep@https://a.test/a.js:1:1", count: 100).joined(separator: "\n")
        let text: String = ScriptErrorReport(script: "inline", error: ScriptError(message: "RangeError", stack: stack)).text
        #expect(text.split(separator: "\n").count == 11)
    }

    @Test func aCrashInARequestListenerKeepsItsStack() async throws {
        let output: CapturedOutput = CapturedOutput()
        try await ScriptOutput.$write.withValue({ output.add($0) }, operation: {
            try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open { tab in
                tab.rootFrame.js.run(
                    script: "test",
                    code: """
                        var request = new XMLHttpRequest();
                        request.onreadystatechange = function () { throw new Error('no'); };
                        request.open('GET', '/x');
                        """,
                    source: "https://a.test/a.js"
                )
            }
        })
        let report: String = try #require(output.lines.first)
        #expect(report.hasPrefix("Script readystatechange event crashed: Error: no\n"))
        #expect(report.contains("@https://a.test/a.js:2:"))
    }
}
