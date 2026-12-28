import Foundation
import Testing

@testable import Engine

@Suite struct DiskCacheLimitTests {
    private static let now: Date = Date(timeIntervalSince1970: 1_000)
    private static let later: Date = now + 100_000

    private static let budget: CacheBudget = CacheBudget(maximum: 84_000)

    private func open(_ check: (URL) async throws -> Void) async throws {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("disk-limit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try await check(folder)
    }

    private func key(_ name: Character) throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name)"), by: .user))
    }

    private func store(_ names: String, in cache: DiskCache, size: Int = 10_000, until end: Date = later, from start: Date = now) async throws {
        for (index, name): (Int, Character) in names.enumerated() {
            let answer: CacheResponse = CacheResponse(status: 200, headers: [:], body: Data(count: size))
            await cache.update(try key(name), with: answer, until: end, now: start + Double(index))
        }
    }

    private func kept(_ names: String, in folder: URL) async throws -> String {
        let reader: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
        var kept: String = ""
        for name: Character in names where await reader.get(try key(name), now: Self.now + 50) != nil { kept.append(name) }
        return kept
    }

    private func bytes(in folder: URL) throws -> Int {
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).reduce(0, { try $0 + Data(contentsOf: $1).count })
    }

    // MARK: - Making room

    @Test func whatWasNotUsedForTheLongestTimeGoesFirst() async throws {
        try await open { folder in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            try await store("abcdefgh", in: cache)
            #expect(await cache.get(try key("a"), now: Self.now + 20) != nil)
            #expect(await cache.size == (try bytes(in: folder)))

            try await store("i", in: cache, from: Self.now + 30)

            #expect(await cache.size == (try bytes(in: folder)))
            #expect(try await kept("abcdefghi", in: folder) == "aefghi")
        }
    }

    @Test func theOrderOfUseIsKnownAfterARestart() async throws {
        try await open { folder in
            let old: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            try await store("abcdefgh", in: old)
            _ = await old.get(try key("a"), now: Self.now + 20)

            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            await cache.readFolder(now: Self.now + 25)
            #expect(await cache.size == (try bytes(in: folder)))
            try await store("i", in: cache, from: Self.now + 30)

            #expect(try await kept("abcdefghi", in: folder) == "aefghi")
        }
    }

    @Test func anAnswerThatIsTooBigRemovesTheOldOne() async throws {
        try await open { folder in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            try await store("a", in: cache)
            try await store("a", in: cache, size: 10_501)
            #expect(try await kept("a", in: folder) == "")
            #expect(await cache.size == 0)
        }
    }

    @Test func replacingAnAnswerDoesNotCountItTwice() async throws {
        try await open { folder in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            for _ in 0..<20 { try await store("a", in: cache) }
            #expect(await cache.size == (try bytes(in: folder)))
        }
    }

    // MARK: - Reading the folder

    @Test func answersWorkBeforeTheFolderIsReadAndAreCountedOnce() async throws {
        try await open { folder in
            try await store("abc", in: DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget))

            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            #expect(await cache.get(try key("a"), now: Self.now + 10) != nil)
            try await store("bd", in: cache, from: Self.now + 20)
            await cache.readFolder(now: Self.now + 30)

            #expect(await cache.size == (try bytes(in: folder)))
            #expect(try await kept("abcd", in: folder) == "abcd")
        }
    }

    @Test func whatIsNoLongerFreshGoesWhenTheFolderIsRead() async throws {
        try await open { folder in
            let old: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            try await store("ab", in: old)
            try await store("cd", in: old, until: Self.now + 5)

            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            await cache.readFolder(now: Self.now + 10)

            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
            #expect(try await kept("abcd", in: folder) == "ab")
        }
    }

    @Test func aFolderOverTheLimitIsMadeSmaller() async throws {
        try await open { folder in
            try await store("abcdefgh", in: DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget))

            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: CacheBudget(maximum: 42_000))
            await cache.readFolder(now: Self.now + 10)

            #expect(try await kept("abcdefgh", in: folder) == "fgh")
            #expect(await cache.size == (try bytes(in: folder)))
        }
    }

    @Test func brokenAndForeignFilesAreRemoved() async throws {
        try await open { folder in
            try await store("a", in: DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget))
            for name: String in ["notes.txt", ".dat.nosync1234", String(repeating: "0", count: 64)] {
                try Data("x".utf8).write(to: folder.appendingPathComponent(name))
            }
            try FileManager.default.createDirectory(at: folder.appendingPathComponent("folder/inside"), withIntermediateDirectories: true)

            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            await cache.readFolder(now: Self.now + 10)

            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
            #expect(try await kept("a", in: folder) == "a")
        }
    }

    @Test func aMissingFolderIsEmpty() async throws {
        try await open { folder in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            await cache.readFolder(now: Self.now)
            #expect(await cache.size == 0)
            try await store("a", in: cache)
            #expect(try await kept("a", in: folder) == "a")
        }
    }

    @Test func filesThatAreGoneAreNoLongerCounted() async throws {
        try await open { folder in
            let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            try await store("abc", in: cache)
            try FileManager.default.removeItem(at: folder)
            for name: Character in "abc" { #expect(await cache.get(try key(name), now: Self.now + 10) == nil) }
            #expect(await cache.size == 0)
        }
    }

    // MARK: - The limits

    @Test(arguments: [(3_146_334_208, 157_316_710), (100_000_000_000, 268_435_456), (0, 0), (-1, 0)])
    func theLimitFollowsTheAvailableSpace(available: Int, expected: Int) {
        #expect(CacheBudget.disk(available: available).total == expected)
    }
}
