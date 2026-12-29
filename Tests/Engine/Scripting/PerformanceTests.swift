import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PerformanceTests {
    @Test func theClockStartsWithThePageAndNeverGoesBack() async throws {
        let js: JSRuntime = makeRuntime()
        let first: Double = try #require(Double(js.evaluate("String(performance.now())") ?? ""))
        try await Task.sleep(nanoseconds: 20_000_000)
        let second: Double = try #require(Double(js.evaluate("String(performance.now())") ?? ""))
        let fresh: Double = try #require(Double(makeRuntime().evaluate("String(performance.now())") ?? ""))

        #expect(first >= 0)
        #expect(second - first >= 19)
        #expect(fresh < second)
    }

    @Test func theOriginPlusTheClockIsTheTimeOfDay() {
        #expect(makeRuntime().evaluate("Math.abs(performance.timeOrigin + performance.now() - Date.now()) < 1000") == true)
    }

    @Test func theOriginStaysTheSame() async throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "var firstOrigin = performance.timeOrigin")
        try await Task.sleep(nanoseconds: 5_000_000)
        #expect(page.frame.js.evaluate("performance.timeOrigin === firstOrigin") == true)
    }

    @Test func timesAreNoFinerThanATenthOfAMillisecond() {
        #expect(makeRuntime().evaluate("""
            var fine = 0;
            for (var i = 0; i < 1000; i++) {
              var tenths = performance.now() * 10;
              if (Math.abs(tenths - Math.round(tenths)) > 1e-6) fine += 1;
            }
            fine === 0
        """) == true)
    }

    @Test func thePageMayReplaceTheObjectButNotBuildOne() {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("var thrown = 'none'; try { new Performance(); } catch (e) { thrown = e.name; } thrown") == "TypeError")
        #expect(js.evaluate("var was = window.performance instanceof Performance; performance = 'mine'; was + performance") == "truemine")
    }

    private func makeRuntime() -> JSRuntime {
        return JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
    }
}
