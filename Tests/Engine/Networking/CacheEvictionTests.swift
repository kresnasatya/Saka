import Foundation
import Testing

@testable import Engine

@Suite struct CacheEvictionTests {
    private static let now: Date = Date(timeIntervalSince1970: 1_000)
    private static let later: Date = now + 600

    // Every answer takes 100 bytes, so 8 fit, and 6 are left after making room.
    private let cache: ResponseCache = ResponseCache(budget: CacheBudget(maximum: 800))

    private func key(_ name: String) throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name)"), by: .user))
    }

    private func store(_ name: String, size: Int = 100, until end: Date? = later) async throws {
        let key: CacheKey = try key(name)
        let body: Data = Data(count: size - key.address.utf8.count - 2)
        await cache.update(key, with: CacheResponse(status: 200, headers: ["a": "b"], body: body), until: end, now: Self.now)
    }

    private func kept(_ names: String, now: Date = now) async throws -> String {
        var kept: String = ""
        for name: Character in names where await cache.get(try key(String(name)), now: now) != nil { kept.append(name) }
        return kept
    }

    // MARK: - Making room

    @Test func whatWasNotUsedForTheLongestTimeGoesFirst() async throws {
        for name: Character in "abcdefgh" { try await store(String(name)) }
        #expect(await cache.size == 800)
        #expect(try await kept("a") == "a")

        try await store("i")

        #expect(await cache.size == 600)
        #expect(try await kept("abcdefghi") == "aefghi")
    }

    @Test func expiredAnswersGoBeforeUsefulOnes() async throws {
        try await store("a")
        for name: Character in "bcd" { try await store(String(name), until: Self.now + 1) }
        for name: Character in "efgh" { try await store(String(name)) }
        let key: CacheKey = try key("i")
        await cache.update(key, with: CacheResponse(status: 200, headers: [:], body: Data(count: 50)), until: Self.later, now: Self.now + 2)

        #expect(try await kept("abcdefghi", now: Self.now + 2) == "aefghi")
    }

    @Test func anAnswerThatIsTooBigIsNotKeptAndRemovesTheOldOne() async throws {
        try await store("a")
        try await store("b")
        try await store("a", size: 101)
        #expect(try await kept("ab") == "b")
        #expect(await cache.size == 100)
    }

    @Test func replacingAnAnswerDoesNotCountItTwice() async throws {
        for _ in 0..<20 { try await store("a") }
        #expect(await cache.size == 100)
    }

    @Test func anAnswerEndsWithItsLifetime() async throws {
        try await store("a")
        #expect(try await kept("a", now: Self.later - 1) == "a")
        #expect(try await kept("a", now: Self.later) == "")
        #expect(await cache.size == 0)
    }

    // MARK: - Little memory

    @Test func aWarningHalvesTheCacheUntilMemoryIsNormalAgain() async throws {
        for name: Character in "abcdefgh" { try await store(String(name)) }
        await cache.adapt(to: .warning, now: Self.now)
        #expect(await cache.size == 400)
        #expect(try await kept("abcdefgh") == "efgh")

        try await store("i")
        #expect(await cache.size == 300)

        await cache.adapt(to: .normal, now: Self.now)
        for name: Character in "jklmn" { try await store(String(name)) }
        #expect(await cache.size == 800)
    }

    @Test func criticalPressureEmptiesTheCacheAndItStillWorks() async throws {
        for name: Character in "abcdefgh" { try await store(String(name)) }
        await cache.adapt(to: .critical, now: Self.now)
        #expect(await cache.size == 0)
        #expect(try await kept("abcdefgh") == "")

        try await store("a")
        #expect(try await kept("a") == "a")
    }

    // MARK: - The limits

    @Test func theLimitsAreTheOnesThatWereChosen() {
        let megabyte: Int = 1024 * 1024
        #expect(CacheBudget.memory.total == 32 * megabyte)
        #expect(CacheBudget.memory.largestAnswer == 4 * megabyte)
    }
}
