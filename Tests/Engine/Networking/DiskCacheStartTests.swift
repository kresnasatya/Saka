import Foundation
import Testing

@testable import Engine

@Suite struct DiskCacheStartTests {
    private func open(_ check: (URL) async throws -> Void) async throws {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("disk-start-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try await check(directory)
    }

    private func start(in directory: URL) async -> ResponseCache {
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: .memory))
        await cache.persist(in: directory)
        return cache
    }

    private func key() throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/a.css"), by: .user))
    }

    private func store(in cache: ResponseCache) async throws {
        let answer: CacheResponse = CacheResponse(status: 200, headers: ["content-type": "text/css"], body: Data("one".utf8))
        await cache.finish(await cache.begin(try key()), with: answer, until: Date() + 600)
        await cache.finishWrites()
    }

    private func files(in directory: URL) -> [String] {
        return (try? FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("Responses").path)) ?? []
    }

    // MARK: - Starting

    @Test func answersAreFoundAgainAfterARestart() async throws {
        try await open { directory in
            var cache: ResponseCache? = await start(in: directory)
            try await store(in: try #require(cache))
            #expect(files(in: directory).count == 1)
            cache = nil

            let restarted: ResponseCache = await start(in: directory)
            #expect(await restarted.get(try key())?.body == Data("one".utf8))
        }
    }

    @Test func aSecondCopyOfTheAppLeavesTheFolderAlone() async throws {
        try await open { directory in
            var first: ResponseCache? = await start(in: directory)
            try await store(in: try #require(first))

            let second: ResponseCache = await start(in: directory)
            #expect(await second.get(try key()) == nil)
            try await store(in: second)
            #expect(files(in: directory).count == 1)

            first = nil
            let third: ResponseCache = await start(in: directory)
            #expect(await third.get(try key()) != nil)
        }
    }

    @Test func startingTwiceKeepsTheSameDisk() async throws {
        try await open { directory in
            let cache: ResponseCache = await start(in: directory)
            await cache.persist(in: directory)
            try await store(in: cache)
            #expect(files(in: directory).count == 1)
        }
    }

    @Test func aPlaceThatCannotBeWrittenLeavesTheMemory() async throws {
        let cache: ResponseCache = await start(in: URL(fileURLWithPath: "/dev/null/Saka"))
        try await store(in: cache)
        #expect(await cache.get(try key()) != nil)
    }

    // MARK: - Available space

    @Test func lessSpaceMakesTheCacheSmallerAndNoneStopsIt() async throws {
        try await open { directory in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: directory), budget: .disk(available: 2_000_000))
            let answer: CacheResponse = CacheResponse(status: 200, headers: [:], body: Data(count: 10_000))
            func update(_ name: String) async throws {
                await cache.update(try #require(CacheKey(WebURL("https://a.example/\(name)"), by: .user)), with: answer, until: Date() + 600)
            }
            for name: Int in 0..<9 { try await update("\(name)") }
            #expect(await cache.size > 90_000)

            await cache.limit(to: .disk(available: 1_000_000))
            #expect((1...50_000).contains(await cache.size))

            await cache.limit(to: .disk(available: 0))
            try await update("new")
            #expect(await cache.size == 0)
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)

            await cache.limit(to: .disk(available: 2_000_000))
            try await update("new")
            #expect(await cache.size > 10_000)
        }
    }
}
