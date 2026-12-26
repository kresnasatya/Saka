import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct PageTimingTests {
    // MARK: - The page

    @Test func aPageKnowsHowItWasLoaded() async throws {
        try await open(reply: .page("<p>x</p>")) { tab, _ in
            let js: JSRuntime = tab.rootFrame.js
            #expect(js.evaluate("""
                var n = performance.getEntriesByType('navigation')[0];
                [n instanceof PerformanceNavigationTiming, n.name === location.href, n.type, n.startTime, n.initiatorType, n.responseStatus, n.redirectCount, n.nextHopProtocol].join()
            """) == "true,true,navigate,0,navigation,200,0,http/1.1")
            #expect(js.evaluate("""
                var order = [n.fetchStart, n.domainLookupStart, n.connectStart, n.connectEnd, n.requestStart, n.responseStart, n.responseEnd, n.domInteractive, n.domContentLoadedEventStart,
                  n.domContentLoadedEventEnd, n.domComplete, n.loadEventStart, n.loadEventEnd];
                order.every(function (x, i) { return i === 0 || x >= order[i - 1]; }) && n.requestStart > 0 && n.duration === n.loadEventEnd && performance.now() >= n.loadEventEnd ? 'in order' : order.join()
            """) == "in order")
            #expect(js.evaluate("var json = n.toJSON(); json.duration === n.loadEventEnd && json.type === 'navigate' && json.entryType === 'navigation'") == true)
            #expect(js.evaluate("performance.measure('m', 'responseEnd', 'domInteractive').duration === n.domInteractive - n.responseEnd") == true)
        }
    }

    @Test func aReloadAndGoingBackAreNamed() async throws {
        try await open(reply: .page("<p>x</p>")) { tab, _ in
            #expect(await kind(in: tab, after: { tab.reload() }) == "reload")
            #expect(await kind(in: tab, after: { tab.load(tab.url.resolve("/next")) }) == "navigate")
            #expect(await kind(in: tab, after: { tab.goBack() }) == "back_forward")
        }
    }

    private func kind(in tab: BrowserTab, after action: () -> Void) async -> String? {
        let old: JSRuntime = tab.rootFrame.js
        action()
        guard await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }) else { return nil }
        return tab.rootFrame.js.evaluate("performance.getEntriesByType('navigation')[0].type")
    }

    @Test func redirectsOnTheOwnSiteAreCountedAndOthersAreHidden() async throws {
        let other: LocalPageServer = try LocalPageServer(reply: .page("<p>target</p>"))
        defer { other.stop() }
        let target: String = try await other.start()
        try await open(reply: .page("<p>x</p>")) { tab, server in
            server.setReply(.redirect(target))
            let old: JSRuntime = tab.rootFrame.js
            tab.load(tab.url.resolve("/away"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            #expect(tab.rootFrame.js.evaluate("var n = performance.getEntriesByType('navigation')[0]; [n.name === location.href, n.redirectCount, n.redirectStart, n.redirectEnd, n.responseStatus].join()") == "true,0,0,0,200")
        }
    }

    // MARK: - Its files

    @Test func theFilesOfAPageAreListedWithTheirTimes() async throws {
        let html: String = "<head><link rel=stylesheet href=/a.css><script src=/b.js></script></head><body><img src=/c.png></body>"
        try await open(reply: .page(html)) { tab, _ in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var x = new XMLHttpRequest(), done = false; x.open('GET', '/d'); x.onloadend = function () { done = true; }; x.send();
                var y = new XMLHttpRequest(); y.open('GET', '/e', false); y.send();
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("done") == true }))
            #expect(js.evaluate("""
                performance.getEntriesByType('resource').map(function (e) { return e.initiatorType + ' ' + e.name.slice(location.origin.length); }).sort().join()
            """) == "img /c.png,link /a.css,script /b.js,xmlhttprequest /d,xmlhttprequest /e")
            #expect(js.evaluate("""
                performance.getEntriesByType('resource').every(function (e) {
                  return e.startTime > 0 && e.requestStart >= e.startTime && e.responseStart >= e.requestStart && e.responseEnd >= e.responseStart && e.duration === e.responseEnd - e.startTime
                    && e.responseStatus === 200 && e.decodedBodySize > 0 && e.transferSize === e.encodedBodySize + 300 && e.responseEnd <= performance.now();
                })
            """) == true)
        }
    }

    @Test func aFileThatCannotBeLoadedIsListedWithoutDetails() async throws {
        try await open(reply: .page("<p>x</p>")) { tab, server in
            let js: JSRuntime = tab.rootFrame.js
            server.setReply(.hangUp)
            js.run(script: "test", code: "var x = new XMLHttpRequest(), done = false; x.open('GET', '/gone'); x.onloadend = function () { done = true; }; x.send();")
            #expect(await ScriptedSite.wait({ js.evaluate("done") == true }))
            #expect(js.evaluate("var e = performance.getEntriesByType('resource')[0]; [e.responseStatus, e.requestStart, e.transferSize, e.responseEnd >= e.startTime].join()") == "0,0,0,true")
        }
    }

    @Test func aBlankFrameHasNoPageLoad() async throws {
        try await IframePage.open(.sameOrigin, files: ["/inner": "<iframe id=g></iframe>"]) { page in
            #expect(page.inner.evaluate("performance.getEntriesByType('navigation').length + ',' + document.getElementById('g').contentWindow.performance.getEntriesByType('navigation').length") == "1,0")
        }
    }

    // MARK: - A full list

    @Test func aFullListAsksForRoomOnce() async throws {
        try await open(reply: .page("<p>x</p>")) { tab, _ in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var asked = 0, record = { name: 'x', initiatorType: 'img', startTime: 0 };
                function count() { return performance.getEntriesByType('resource').length; }
                performance.setResourceTimingBufferSize(2); performance.onresourcetimingbufferfull = function () { asked++; if (asked === 1) performance.setResourceTimingBufferSize(3); };
                for (var i = 0; i < 5; i++) __resourceBuffer.add(record);
            """)
            #expect(js.evaluate("count()") == 2)
            #expect(await ScriptedSite.wait({ js.evaluate("asked") == 2 }))
            #expect(js.evaluate("var full = count(); performance.clearResourceTimings(); __resourceBuffer.add(record); full + ',' + count()") == "3,1")
        }
    }

    private func open(reply: LocalPageServer.Reply, _ check: (BrowserTab, LocalPageServer) async throws -> Void) async throws {
        let server: LocalPageServer = try LocalPageServer(reply: reply)
        defer { server.stop() }
        try await ServedPage.open(server) { tab in try await check(tab, server) }
    }
}
