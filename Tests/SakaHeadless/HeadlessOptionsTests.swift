import Testing

@testable import SakaHeadless

@Suite struct HeadlessOptionsTests {
    @Test func traceHasItsOwnFileNextToTheOneOfTheApp() throws {
        let options: HeadlessOptions = try #require(parseArguments(["about:blank"]))

        #expect(options.output.tracePath == "browser-headless.trace")
    }

    @Test func givenTracePathReplacesTheDefault() throws {
        let options: HeadlessOptions = try #require(parseArguments(["about:blank", "--trace", "/tmp/run.trace"]))

        #expect(options.output.tracePath == "/tmp/run.trace")
    }
}
