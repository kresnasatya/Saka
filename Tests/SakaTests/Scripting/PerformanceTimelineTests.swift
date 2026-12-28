import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PerformanceTimelineTests {
    @Test func marksAndMeasuresAreListedInTheOrderOfTheirTimes() {
        #expect(result("""
            performance.mark('b', { startTime: 20, detail: { x: 1 } }); performance.mark('a', { startTime: 10 }); performance.measure('m', 'a', 'b');
            log.push(performance.getEntries().map(function (e) { return e.entryType + ' ' + e.name + ' ' + e.startTime + '+' + e.duration; }).join('|'));
            log.push(performance.getEntriesByType('mark').length, performance.getEntriesByName('a')[0].name, performance.getEntriesByName('a', 'measure').length, performance.getEntriesByType('x').length);
            log.push(performance.getEntriesByName('b')[0].detail.x);
        """) == "mark a 10+0|measure m 10+10|mark b 20+0,2,a,0,0,1")
    }

    @Test(arguments: [
        ("performance.measure('m', { start: 5, end: 9 })", "5+4"), ("performance.measure('m', { start: 5, duration: 2 })", "5+2"), ("performance.measure('m', { duration: 2, end: 9 })", "7+2"),
        ("performance.mark('s', { startTime: 3 }); performance.mark('s', { startTime: 4 }); performance.measure('m', { start: 's', end: 9 })", "4+5"), ("performance.measure('m', undefined, performance.mark('e', { startTime: 8 }).name)", "0+8"),
        ("performance.measure('m', 'navigationStart', performance.mark('e', { startTime: 8 }).name)", "0+8"),
    ])
    func measuresCanBeGivenInManyWays(code: String, expected: String) {
        #expect(result(code + "; var m = performance.getEntriesByName('m')[0]; log.push(m.startTime + '+' + m.duration);") == expected)
    }

    @Test func aMarkIsMadeNow() {
        #expect(result("""
            var before = performance.now(), m = performance.mark('x'), after = performance.now(), n = performance.measure('n');
            log.push(m.startTime >= before && m.startTime <= after, m.detail === null, n.startTime, n.duration >= after, m instanceof PerformanceMark && m instanceof PerformanceEntry, performance instanceof EventTarget);
            log.push(Object.keys(m.toJSON()).sort().join('+'), Object.prototype.toString.call(n), new PerformanceMark('loose').name, performance.getEntries().length);
        """) == "true,true,0,true,true,true,detail+duration+entryType+name+startTime,[object PerformanceMeasure],loose,2")
    }

    @Test func clearingRemovesOnlyWhatIsAskedFor() {
        #expect(result("""
            performance.mark('a'); performance.mark('b'); performance.measure('a'); performance.clearMarks('a'); log.push(performance.getEntries().length);
            performance.clearMarks(); log.push(performance.getEntries().length); performance.clearMeasures('x'); performance.clearMeasures(); log.push(performance.getEntries().length);
        """) == "2,1,0")
    }

    @Test(arguments: [
        ("performance.mark()", "TypeError"), ("performance.mark('x', { startTime: -1 })", "TypeError"), ("performance.mark('x', { startTime: NaN })", "TypeError"), ("performance.mark('domComplete')", "SyntaxError"),
        ("performance.mark('x', { detail: function () {} })", "DataCloneError"), ("performance.measure('x', 'missing')", "SyntaxError"), ("performance.measure('x', { start: 1, end: 2, duration: 1 })", "TypeError"),
        ("performance.measure('x', { duration: 1 })", "TypeError"), ("performance.measure('x', { start: 1 }, 'y')", "TypeError"), ("performance.measure('x', { start: -1 })", "TypeError"), ("performance.getEntriesByType()", "TypeError"),
        ("new PerformanceEntry()", "TypeError"), ("new PerformanceMeasure()", "TypeError"), ("PerformanceEntry.prototype.name", "TypeError"), ("performance.getEntries.call({})", "TypeError"),
    ])
    func refuses(code: String, expected: String) {
        #expect(result("try { \(code); log.push('none'); } catch (error) { log.push(error.name); }") == expected)
    }

    @Test func theListIsACopy() {
        #expect(result("performance.mark('a'); performance.getEntries().pop(); log.push(performance.getEntries().length, performance.getEntries()[0] === performance.getEntries()[0]);") == "1,true")
    }

    @Test func workersHaveItToo() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var got, w = new Worker(URL.createObjectURL(new Blob([\"performance.mark('a'); postMessage(performance.getEntries().length);\"]))); w.onmessage = function (e) { got = e.data; };")
            #expect(await ScriptedSite.wait({ js.evaluate("got === 1") == true }))
        }
    }

    private func result(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: "var log = [];\n" + code)
        return js.evaluate("log.join()")
    }
}
