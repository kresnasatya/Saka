import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AnimationFrameTests {
    @Test func eachRequestGetsItsOwnHandle() {
        withRuntime({ js in
            js.run(script: "test", code: "var f = function () {}, a = requestAnimationFrame(f), b = requestAnimationFrame(f);")
            #expect(js.evaluate("[typeof a, a > 0, b > a].join()") == "number,true,true")
        })
    }

    @Test func allCallbacksOfAFrameGetTheSameTime() {
        withRuntime({ js in
            js.run(script: "test", code: """
                var before = performance.now(), times = [], counts = [];
                function note(time) { times.push(time); counts.push(arguments.length); for (var end = performance.now() + 2; performance.now() < end;) {} }
                requestAnimationFrame(note); requestAnimationFrame(note);
            """)
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("[counts.join('+'), times[0] === times[1], times[0] >= before, times[0] <= performance.now()].join()") == "1+1,true,true,true")
        })
    }

    @Test func aCallbackRunsOnceAndANewOneWaitsForTheNextFrame() {
        withRuntime({ js in
            js.run(script: "test", code: "var log = []; requestAnimationFrame(function () { log.push(1); requestAnimationFrame(function () { log.push(3); }); }); requestAnimationFrame(function () { log.push(2); });")
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("log.join()") == "1,2")
            js.runAnimationFrameCallbacks()
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("log.join()") == "1,2,3")
        })
    }

    @Test func aCanceledCallbackDoesNotRun() {
        withRuntime({ js in
            js.run(script: "test", code: "var log = [], a = requestAnimationFrame(function () { log.push('a'); }); requestAnimationFrame(function () { log.push('b'); }); var result = cancelAnimationFrame(a);")
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("[result === undefined, log.join()].join()") == "true,b")
        })
    }

    @Test func aCallbackCanCancelALaterOneOfTheSameFrame() {
        withRuntime({ js in
            js.run(script: "test", code: "var log = [], b; requestAnimationFrame(function () { log.push('a'); cancelAnimationFrame(b); }); b = requestAnimationFrame(function () { log.push('b'); }); requestAnimationFrame(function () { log.push('c'); });")
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("log.join()") == "a,c")
        })
    }

    @Test(arguments: ["0", "-1", "999", "undefined", "null", "'x'", "{}", "done"])
    func cancelingAnUnknownHandleDoesNothing(handle: String) {
        withRuntime({ js in
            js.run(script: "test", code: "var log = [], done = requestAnimationFrame(function () {});")
            js.runAnimationFrameCallbacks()
            js.run(script: "test", code: "requestAnimationFrame(function () { log.push('ran'); }); cancelAnimationFrame(\(handle)); log.push('kept');")
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("log.join()") == "kept,ran")
        })
    }

    @Test func anErrorDoesNotStopTheOtherCallbacks() {
        withRuntime({ js in
            js.run(script: "test", code: "var log = []; requestAnimationFrame(function () { throw new Error('x'); }); requestAnimationFrame(function () { log.push('next'); });")
            js.runAnimationFrameCallbacks()
            #expect(js.evaluate("log.join()") == "next")
        })
    }

    @Test(arguments: ["requestAnimationFrame()", "requestAnimationFrame(null)", "requestAnimationFrame('log')", "requestAnimationFrame({})", "cancelAnimationFrame()"])
    func aWrongArgumentIsRefused(code: String) {
        withRuntime({ js in
            #expect(js.evaluate("(function () { try { \(code); } catch (error) { return error.name; } return 'none'; })()") == "TypeError")
            js.runAnimationFrameCallbacks()
        })
    }

    private func withRuntime(_ check: (JSRuntime) -> Void) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        withExtendedLifetime(page, { check(JSRuntime(frame: page.frame)) })
    }
}
