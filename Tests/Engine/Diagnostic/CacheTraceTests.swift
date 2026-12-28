import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CacheTraceTests {
    @Test func aLoadedPageWritesWhereItsFilesCameFrom() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        let trace: String = NSTemporaryDirectory() + "cache-\(UUID().uuidString).trace"
        defer { try? FileManager.default.removeItem(atPath: trace) }
        let browser: Browser = Browser(tracePath: trace)
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL(try await server.start()))
        browser.pauseAnimationTimer()

        #expect(await ScriptedSite.wait({ ((try? String(contentsOfFile: trace, encoding: .utf8)) ?? "").contains("\"load.cache\"") }))
        let json: Any = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: trace)))
        let events: [[String: Any]] = try #require((json as? [String: Any])?["traceEvents"] as? [[String: Any]])
        let counters: [String: Int] = try #require(events.first(where: { $0["name"] as? String == "load.cache" })?["args"] as? [String: Int])
        #expect(Set(counters.keys).isSuperset(of: ["memoryHit.count", "memoryHit.bytes", "diskHit.count", "download.count", "notKept.count"]))
        #expect(try #require(counters["download.count"]) >= 1)
    }
}
