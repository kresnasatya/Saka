import Foundation
import Testing

@testable import Engine

@Suite struct DiskBackedCacheTests {
    private static let now: Date = Date(timeIntervalSince1970: 1_000)
    private static let later: Date = now + 600
    private static let css: [String: String] = ["content-type": "text/css"]

    private func open(_ check: (ResponseCache, URL) async throws -> Void) async throws {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("disk-backed-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try await check(await start(on: folder), folder)
    }

    private func start(on folder: URL) async -> ResponseCache {
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: CacheBudget(maximum: 8_000)))
        await cache.use(DiskCache(folder: DiskCacheFolder(address: folder), budget: CacheBudget(maximum: 80_000)))
        return cache
    }

    private func key(_ name: String = "a") throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name)"), by: .user))
    }

    private func answer(_ text: String, _ headers: [String: String] = css) -> CacheResponse {
        return CacheResponse(status: 200, headers: headers, body: Data(text.utf8))
    }

    private func store(_ answer: CacheResponse, in cache: ResponseCache, until end: Date? = later) async throws {
        await cache.finish(await cache.begin(try key()), with: answer, until: end, now: Self.now)
    }

    private func text(in cache: ResponseCache) async throws -> String? {
        return await cache.get(try key(), now: Self.now).map({ String(decoding: $0.body, as: UTF8.self) })
    }

    private func files(in folder: URL) -> [URL] {
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    // MARK: - Memory first, then disk

    @Test func anAnswerFromTheDiskIsKeptInMemoryAgain() async throws {
        try await open { cache, folder in
            try await store(answer("one"), in: cache)
            await cache.finishWrites()

            let restarted: ResponseCache = await start(on: folder)
            #expect(try await text(in: restarted) == "one")
            try FileManager.default.removeItem(at: folder)
            #expect(try await text(in: restarted) == "one")
        }
    }

    @Test func littleMemoryEmptiesOnlyTheMemory() async throws {
        try await open { cache, _ in
            try await store(answer("one"), in: cache)
            await cache.adapt(to: .critical, now: Self.now)
            #expect(try await text(in: cache) == "one")
        }
    }

    @Test func aBigAnswerIsOnlyOnTheDisk() async throws {
        try await open { cache, folder in
            let big: String = String(repeating: "x", count: 5_000)
            try await store(answer(big), in: cache)
            #expect(try await text(in: cache) == big)
            #expect(try await text(in: cache) == big)
            try FileManager.default.removeItem(at: folder)
            #expect(try await text(in: cache) == nil)
        }
    }

    @Test func withoutADiskOnlyTheMemoryIsUsed() async throws {
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: CacheBudget(maximum: 8_000)))
        try await store(answer("one"), in: cache)
        #expect(try await text(in: cache) == "one")
        await cache.adapt(to: .critical, now: Self.now)
        #expect(try await text(in: cache) == nil)
    }

    // MARK: - Replacing

    @Test func anAnswerThatCannotBeKeptIsGoneFromBothAtOnce() async throws {
        try await open { cache, folder in
            for _ in 0..<20 {
                try await store(answer("old"), in: cache)
                try await store(answer("new"), in: cache, until: nil)
                #expect(try await text(in: cache) == nil)
            }
            #expect(files(in: folder).isEmpty)
        }
    }

    @Test(arguments: [later, nil])
    func aSlowOlderAnswerDoesNotReplaceANewerOne(end: Date?) async throws {
        try await open { cache, folder in
            let slow: RequestOrder.Ticket = await cache.begin(try key())
            let quick: RequestOrder.Ticket = await cache.begin(try key())
            await cache.finish(quick, with: answer("new"), until: end, now: Self.now)
            await cache.finish(slow, with: answer("old"), until: Self.later, now: Self.now)
            await cache.finishWrites()

            let expected: String? = end == nil ? nil : "new"
            #expect(try await text(in: cache) == expected)
            #expect(try await text(in: await start(on: folder)) == expected)
        }
    }

    @Test func aRequestThatFailsChangesNothing() async throws {
        try await open { cache, _ in
            try await store(answer("one"), in: cache)
            await cache.cancel(await cache.begin(try key()))
            #expect(try await text(in: cache) == "one")
        }
    }

    // MARK: - Private data

    @Test(arguments: [
        ("text/css; charset=utf-8", true), ("text/javascript", true), ("application/javascript", true), ("image/png", true),
        ("IMAGE/SVG+XML", true), ("font/woff2", true), ("application/font-woff", true),
        ("text/html; charset=utf-8", false), ("application/xhtml+xml", false), ("application/json", false), ("application/ld+json", false),
        ("text/plain", false), ("application/pdf", false), ("", false), (nil, false),
    ] as [(String?, Bool)])
    func onlyPartsOfAPageAreWrittenToTheDisk(type: String?, isWritten: Bool) async throws {
        try await open { cache, folder in
            try await store(answer("x", type.map({ ["content-type": $0] }) ?? [:]), in: cache)
            await cache.finishWrites()
            #expect(try await text(in: cache) == "x")
            #expect(files(in: folder).count == (isWritten ? 1 : 0))
        }
    }

    @Test func aPageThatTakesThePlaceOfAnImageRemovesItFromTheDisk() async throws {
        try await open { cache, folder in
            try await store(answer("image", ["content-type": "image/png"]), in: cache)
            try await store(answer("page", ["content-type": "text/html"]), in: cache)
            await cache.finishWrites()
            #expect(files(in: folder).isEmpty)
            #expect(try await text(in: cache) == "page")
        }
    }

    @Test func cookiesAreNotWrittenToTheDisk() async throws {
        try await open { cache, folder in
            let headers: [String: String] = Self.css.merging(["set-cookie": "login=secret", "set-cookie2": "login=secret", "x-kept": "yes"], uniquingKeysWith: { $1 })
            try await store(answer("one", headers), in: cache)
            await cache.finishWrites()

            let file: Data = try Data(contentsOf: try #require(files(in: folder).first))
            #expect(file.range(of: Data("secret".utf8)) == nil)
            #expect(await start(on: folder).get(try key(), now: Self.now)?.headers == ["content-type": "text/css", "x-kept": "yes"])
        }
    }
}
