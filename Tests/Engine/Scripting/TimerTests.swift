import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TimerTests {
    @Test func everyTimerGetsItsOwnPositiveHandle() async throws {
        try await open { tab in
            let result: Bool? = tab.rootFrame.js.evaluate("""
                var a = setTimeout(function () {}, 60000);
                var b = setInterval(function () {}, 60000);
                var c = setTimeout(function () {}, 60000);
                a > 0 && b > a && c > b
            """)
            #expect(result == true)
        }
    }

    @Test func extraArgumentsReachTheCallback() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var got = '';
                setTimeout(function (a, b) { got = [a, b, arguments.length, this === window].join('|'); }, 1, 'x', 2);
            """)
            #expect(await wait(tab, "got !== ''"))
            #expect(tab.rootFrame.js.evaluate("got") == "x|2|2|true")
        }
    }

    @Test func intervalArgumentsReachEveryCall() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var got = [];
                var id = setInterval(function (a) { got.push(a); if (got.length === 2) clearInterval(id); }, 1, 'x');
            """)
            #expect(await wait(tab, "got.length >= 2"))
            #expect(tab.rootFrame.js.evaluate("got.join('|')") == "x|x")
        }
    }

    @Test(arguments: ["", ", undefined", ", NaN", ", -5", ", Infinity", ", 'soon'"])
    func aMissingOrInvalidDelayMeansNoDelay(delay: String) async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: "var ran = false; setTimeout(function () { ran = true; }\(delay))")
            #expect(await wait(tab, "ran"))
        }
    }

    @Test(arguments: ["", ", undefined", ", NaN", ", 0", ", -5", ", Infinity", ", 'soon'"])
    func anIntervalWithAMissingOrInvalidDelayRepeatsWithoutCrashing(delay: String) async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var count = 0;
                var id = setInterval(function () { count += 1; if (count === 3) clearInterval(id); }\(delay));
            """)
            #expect(await wait(tab, "count >= 3"))
        }
    }

    @Test(arguments: ["clearTimeout", "clearInterval"])
    func aClearedTimeoutNeverRuns(clear: String) async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false, done = false, cleared = false;
                setTimeout(function () { done = true; }, 100);
                \(clear)(setTimeout(function () { ran = true; }, 1));
                cleared = true;
            """)
            #expect(await wait(tab, "done"))
            #expect(tab.rootFrame.js.evaluate("cleared && !ran") == true)
        }
    }

    @Test func clearTimeoutStopsAnInterval() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false, done = false, cleared = false;
                setTimeout(function () { done = true; }, 100);
                clearTimeout(setInterval(function () { ran = true; }, 1));
                cleared = true;
            """)
            #expect(await wait(tab, "done"))
            #expect(tab.rootFrame.js.evaluate("cleared && !ran") == true)
        }
    }

    @Test func clearingAnUnknownHandleLeavesOtherTimersAlone() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false, cleared = false;
                setTimeout(function () { ran = true; }, 1);
                [undefined, null, 0, -1, 999, 'x'].forEach(function (handle) { clearTimeout(handle); });
                cleared = true;
            """)
            #expect(await wait(tab, "ran"))
            #expect(tab.rootFrame.js.evaluate("cleared") == true)
        }
    }

    @Test func aStringRunsAsAGlobalScript() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                (function () {
                    var hidden = 1;
                    setTimeout("var scope = typeof hidden; const kept = 'yes'; var ran = true;", 1, 'ignored');
                })();
            """)
            #expect(await wait(tab, "typeof ran !== 'undefined'"))
            #expect(tab.rootFrame.js.evaluate("[scope, kept].join('|')") == "undefined|yes")
        }
    }

    @Test func aStringIntervalRepeatsUntilCleared() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var count = 0;
                var id = setInterval("count += 1; if (count === 3) clearInterval(id);", 1);
            """)
            #expect(await wait(tab, "count >= 3"))
        }
    }

    @Test func aClearedStringTimeoutNeverRuns() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false, done = false;
                clearTimeout(setTimeout("ran = true", 1));
                setTimeout("done = true", 100);
            """)
            #expect(await wait(tab, "done"))
            #expect(tab.rootFrame.js.evaluate("ran") == false)
        }
    }

    @Test func anObjectIsTurnedIntoCodeWhenTheTimerIsSet() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var got = '', text = "got = 'first'";
                setTimeout({ toString: function () { return text; } }, 1);
                text = "got = 'second'";
            """)
            #expect(await wait(tab, "got !== ''"))
            #expect(tab.rootFrame.js.evaluate("got") == "first")
        }
    }

    @Test(arguments: ["'if ('", "'missingName()'", "\"throw new Error('expected by TimerTests')\"", "''", "null", "undefined"])
    func aBadStringDoesNotStopTheNextTimer(handler: String) async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false;
                setTimeout(\(handler), 1);
                setTimeout("ran = true", 20);
            """)
            #expect(await wait(tab, "ran"))
        }
    }

    @Test func aTimeoutThatThrowsDoesNotStopTheNextOne() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: """
                var ran = false;
                setTimeout(function () { throw new Error('expected by TimerTests'); }, 1);
                setTimeout(function () { ran = true; }, 20);
            """)
            #expect(await wait(tab, "ran"))
        }
    }

    @Test func aTimeoutFromThePreviousPageDoesNotRunInTheNewOne() async throws {
        try await open { tab in
            let old: JSRuntime = tab.rootFrame.js
            old.run(script: "test", code: "setTimeout(function () {}, 300)")
            tab.load(WebURL("https://" + tab.url.host + "/second"))
            try #require(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))

            tab.rootFrame.js.run(script: "test", code: """
                var early = false, done = false;
                setTimeout(function () { early = true; }, 60000);
                setTimeout(function () { done = true; }, 600);
            """)

            #expect(await wait(tab, "done"))
            #expect(tab.rootFrame.js.evaluate("early") == false)
        }
    }

    @Test func anIntervalFromThePreviousPageDoesNotRunInTheNewOne() async throws {
        try await open { tab in
            let old: JSRuntime = tab.rootFrame.js
            old.run(script: "test", code: "setInterval(function () {}, 5)")
            tab.load(WebURL("https://" + tab.url.host + "/second"))
            try #require(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))

            tab.rootFrame.js.run(script: "test", code: """
                var early = false, done = false;
                setInterval(function () { early = true; }, 60000);
                setTimeout(function () { done = true; }, 100);
            """)

            #expect(await wait(tab, "done"))
            #expect(tab.rootFrame.js.evaluate("early") == false)
            #expect(old.evaluate("true") == true)
        }
    }

    @Test func aPageWithARunningIntervalIsReleased() async throws {
        weak var released: Frame?
        try await open { tab in
            released = tab.rootFrame
            tab.rootFrame.js.run(script: "test", code: "setInterval(function () {}, 60000)")
        }
        #expect(await ScriptedSite.wait({ released == nil }))
    }

    @Test func aClearedIntervalStopsFiring() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: "var n = 0; var id = setInterval(function () { n++; }, 2);")
            #expect(await wait(tab, "n >= 3"))
            tab.rootFrame.js.run(script: "test", code: "clearInterval(id); var at = n;")
            try await Task.sleep(nanoseconds: 80_000_000)
            #expect(tab.rootFrame.js.evaluate("n - at <= 1") == true)
        }
    }

    @Test func aTimerOfAReplacedPageNeverRuns() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: "setTimeout(function () { parent.late = true; }, 60); window.name = 'first';")
            let old: JSRuntime = tab.rootFrame.js
            tab.load(tab.url.resolve("/second"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            try await Task.sleep(nanoseconds: 120_000_000)
            #expect(tab.rootFrame.js.evaluate("typeof late") == "undefined")
        }
    }

    private func wait(_ tab: BrowserTab, _ condition: String) async -> Bool {
        return await ScriptedSite.wait({ tab.rootFrame.js.evaluate(condition) == true })
    }

    private func open(_ check: (BrowserTab) async throws -> Void) async throws {
        let page: String = "<html><body><p>x</p></body></html>"
        try await ScriptedSite(files: ["/": page, "/second": page]).open(check)
    }
}
