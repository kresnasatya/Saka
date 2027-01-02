import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct CacheStatisticsTests {
    private func open(_ check: (URL) async throws -> Void) async throws {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("statistics-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try await check(directory)
    }

    private func key(_ name: String) throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://secret.example/\(name)"), by: .user))
    }

    private func store(_ name: String, in cache: ResponseCache, size: Int = 100, until end: Date? = Date() + 600) async throws {
        let answer: CacheResponse = CacheResponse(status: 200, headers: ["content-type": "text/css"], body: Data(count: size))
        await cache.finish(await cache.begin(try key(name)), with: answer, until: end)
        await cache.finishWrites()
    }

    private func start(in directory: URL, memory: Int = 1_000_000, saveDelay: Duration = .seconds(2)) async -> ResponseCache {
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: CacheBudget(maximum: memory)), statisticsSaveDelay: saveDelay)
        await cache.persist(in: directory)
        return cache
    }

    // MARK: - Counting

    @Test func everyAnswerIsCountedWhereItCameFrom() async throws {
        try await open { directory in
            let cache: ResponseCache = await start(in: directory)
            #expect(await cache.get(try key("a")) == nil)
            try await store("a", in: cache)
            _ = await cache.get(try key("a"))
            _ = await cache.get(try key("a"))
            await cache.adapt(to: .critical)
            _ = await cache.get(try key("a"))
            try await store("b", in: cache, size: 50, until: nil)

            let statistics: CacheStatistics = await cache.statistics
            #expect(statistics[.download] == CacheStatistics.Tally(count: 2, bytes: 150))
            #expect(statistics[.notKept] == CacheStatistics.Tally(count: 1, bytes: 50))
            #expect(statistics[.memoryHit] == CacheStatistics.Tally(count: 2, bytes: 200))
            #expect(statistics[.diskHit] == CacheStatistics.Tally(count: 1, bytes: 100))
            #expect(statistics[.removedFromMemory] == CacheStatistics.Tally())
        }
    }

    @Test func aFailedRequestIsNotCounted() async throws {
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: .memory))
        await cache.cancel(await cache.begin(try key("a")))
        #expect(await cache.statistics[.download] == CacheStatistics.Tally())
    }

    @Test func whatIsRemovedToMakeRoomIsCounted() async throws {
        try await open { directory in
            let cache: ResponseCache = await start(in: directory, memory: 8_000)
            for name: Int in 0..<20 { try await store("\(name)", in: cache, size: 900) }
            let removed: CacheStatistics.Tally = await cache.statistics[.removedFromMemory]
            #expect(removed.count > 0)
            #expect(removed.bytes >= removed.count * 900)
        }
    }

    @Test func onlyRoomCountsNotExpiredAnswers() {
        let now: Date = Date(timeIntervalSince1970: 1_000)
        var index: DiskCacheIndex = DiskCacheIndex()
        for (name, end): (String, Double) in [("old", -1), ("a", 10), ("b", 10)] {
            index.insert(DiskCacheIndex.Entry(size: 100, end: now + end, lastUse: now), for: name)
        }
        let evicted: DiskCacheIndex.Evicted = index.evict(downTo: 100, now: now)
        #expect(evicted.names.count == 2)
        #expect(evicted.forRoom == CacheStatistics.Tally(count: 1, bytes: 100))
    }

    // MARK: - Keeping the totals

    @Test func theTotalsGoOnAfterARestart() async throws {
        try await open { directory in
            var cache: ResponseCache? = await start(in: directory)
            try await store("a", in: try #require(cache))
            let since: Date? = await cache?.statistics.since
            await cache?.saveStatistics()
            cache = nil

            let restarted: ResponseCache = await start(in: directory)
            try await store("b", in: restarted)
            #expect(await restarted.statistics[.download] == CacheStatistics.Tally(count: 2, bytes: 200))
            #expect(await restarted.statistics.since == since)
        }
    }

    @Test func theFileHasNoAddresses() async throws {
        try await open { directory in
            let cache: ResponseCache = await start(in: directory)
            try await store("a", in: cache)
            await cache.saveStatistics()
            let text: String = try String(contentsOf: directory.appendingPathComponent("statistics.json"), encoding: .utf8)
            #expect(text.contains("download"))
            #expect(!text.contains("example"))
        }
    }

    @Test func aBrokenFileStartsAgainFromZero() async throws {
        try await open { directory in
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("broken".utf8).write(to: directory.appendingPathComponent("statistics.json"))
            let cache: ResponseCache = await start(in: directory)
            #expect(await cache.statistics[.download] == CacheStatistics.Tally())
            try await store("a", in: cache)
            #expect(await cache.statistics[.download].count == 1)
        }
    }

    @Test func theTotalsAreSavedByThemselves() async throws {
        try await open { directory in
            let cache: ResponseCache = await start(in: directory, saveDelay: .milliseconds(20))
            try await store("a", in: cache)
            let file: URL = directory.appendingPathComponent("statistics.json")
            #expect(await ScriptedSite.wait({ FileManager.default.fileExists(atPath: file.path) }))
        }
    }
}
