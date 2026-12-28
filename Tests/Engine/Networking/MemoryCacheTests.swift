import Foundation
import Testing

@testable import Engine

@Suite final class MemoryCacheTests {
    private static let now: Date = Date(timeIntervalSince1970: 1_000)
    private static let later: Date = now + 600

    private var cache: MemoryCache = MemoryCache(budget: CacheBudget(maximum: 800))

    private func key(_ name: String) throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name)"), by: .user))
    }

    private func store(_ name: String, size: Int = 100, until end: Date? = later) throws {
        let key: CacheKey = try key(name)
        let body: Data = Data(count: size - key.address.utf8.count - 2)
        cache.update(key, with: CacheResponse(status: 200, headers: ["a": "b"], body: body), until: end, now: Self.now)
    }

    private func kept(_ names: String, now: Date = now) throws -> String {
        var kept: String = ""
        for name: Character in names where cache.get(try key(String(name)), now: now) != nil { kept.append(name) }
        return kept
    }

    // MARK: - Making room

    @Test func whatWasNotUsedForTheLongestTimeGoesFirst() throws {
        for name: Character in "abcdefgh" { try store(String(name)) }
        #expect(cache.size == 800)
        #expect(try kept("a") == "a")

        try store("i")

        #expect(cache.size == 600)
        #expect(try kept("abcdefghi") == "aefghi")
    }

    @Test func expiredAnswersGoBeforeUsefulOnes() throws {
        try store("a")
        for name: Character in "bcd" { try store(String(name), until: Self.now + 1) }
        for name: Character in "efgh" { try store(String(name)) }
        let key: CacheKey = try key("i")
        cache.update(key, with: CacheResponse(status: 200, headers: [:], body: Data(count: 50)), until: Self.later, now: Self.now + 2)

        #expect(try kept("abcdefghi", now: Self.now + 2) == "aefghi")
    }

    @Test func anAnswerThatIsTooBigIsNotKeptAndRemovesTheOldOne() throws {
        try store("a")
        try store("b")
        try store("a", size: 101)
        #expect(try kept("ab") == "b")
        #expect(cache.size == 100)
    }

    @Test func replacingAnAnswerDoesNotCountItTwice() throws {
        for _ in 0..<20 { try store("a") }
        #expect(cache.size == 100)
    }

    @Test func anAnswerEndsWithItsLifetime() throws {
        try store("a")
        #expect(try kept("a", now: Self.later - 1) == "a")
        #expect(try kept("a", now: Self.later) == "")
        #expect(cache.size == 0)
    }

    // MARK: - Little memory

    @Test func aWarningHalvesTheCacheUntilMemoryIsNormalAgain() throws {
        for name: Character in "abcdefgh" { try store(String(name)) }
        cache.adapt(to: .warning, now: Self.now)
        #expect(cache.size == 400)
        #expect(try kept("abcdefgh") == "efgh")

        try store("i")
        #expect(cache.size == 300)

        cache.adapt(to: .normal, now: Self.now)
        for name: Character in "jklmn" { try store(String(name)) }
        #expect(cache.size == 800)
    }

    @Test func criticalPressureEmptiesTheCacheAndItStillWorks() throws {
        for name: Character in "abcdefgh" { try store(String(name)) }
        cache.adapt(to: .critical, now: Self.now)
        #expect(cache.size == 0)
        #expect(try kept("abcdefgh") == "")

        try store("a")
        #expect(try kept("a") == "a")
    }

    // MARK: - The limits

    @Test func theLimitsAreTheOnesThatWereChosen() {
        let megabyte: Int = 1024 * 1024
        #expect(CacheBudget.memory.total == 32 * megabyte)
        #expect(CacheBudget.memory.largestAnswer == 4 * megabyte)
    }
}
