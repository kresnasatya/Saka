import Foundation
import Testing

@testable import Engine

@Suite struct DiskCacheTests {
    private static let now: Date = Date(timeIntervalSince1970: 1_000)
    private static let later: Date = now + 600
    private static let budget: CacheBudget = CacheBudget(maximum: 1_000_000)

    private func open(_ check: (DiskCache, URL) async throws -> Void) async throws {
        let parent: URL = FileManager.default.temporaryDirectory.appendingPathComponent("disk-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: parent) }
        let folder: URL = parent.appendingPathComponent("Responses")
        try await check(DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget), folder)
    }

    private func key(_ name: String, by initiator: RequestInitiator = .user) throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name)"), by: initiator))
    }

    private func answer(_ text: String) -> CacheResponse {
        return CacheResponse(status: 200, headers: ["content-type": "text/css"], body: Data(text.utf8))
    }

    private func text(_ name: String, in cache: DiskCache, now: Date = now) async throws -> String? {
        return await cache.get(try key(name), now: now).map({ String(decoding: $0.response.body, as: UTF8.self) })
    }

    private func files(in folder: URL) -> [URL] {
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    // MARK: - Storing

    @Test func anAnswerIsStillThereAfterARestart() async throws {
        try await open { cache, folder in
            #expect(try await text("a", in: cache) == nil)
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)

            let restarted: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: Self.budget)
            #expect(try await text("a", in: restarted) == "one")
            #expect(try await text("b", in: restarted) == nil)
            #expect(await restarted.get(try key("a"), now: Self.now)?.lifetime.end == Self.later)
        }
    }

    @Test func aNewAnswerReplacesTheOldOne() async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            await cache.update(try key("a"), with: answer("two"), until: Self.later, now: Self.now)
            #expect(try await text("a", in: cache) == "two")
            #expect(files(in: folder).count == 1)
        }
    }

    @Test(arguments: [nil, now])
    func anAnswerThatCannotBeKeptRemovesTheOldOne(end: Date?) async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            await cache.update(try key("a"), with: answer("two"), until: end, now: Self.now)
            #expect(try await text("a", in: cache) == nil)
            #expect(files(in: folder).isEmpty)
        }
    }

    @Test func everySiteInTheAddressBarHasItsOwnFile() async throws {
        try await open { cache, folder in
            let sites: [RequestInitiator] = ["https://one.example/", "https://two.example/"].map({ .page(Site(WebURL($0))) })
            for initiator: RequestInitiator in sites {
                await cache.update(try key("a", by: initiator), with: answer("x"), until: Self.later, now: Self.now)
            }
            #expect(files(in: folder).count == 2)
            #expect(try await text("a", in: cache) == nil)
        }
    }

    // MARK: - What can go wrong

    @Test(arguments: [later, now - 1])
    func anAnswerOutsideItsLifetimeIsRemoved(time: Date) async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            #expect(try await text("a", in: cache, now: time) == nil)
            #expect(files(in: folder).isEmpty)
        }
    }

    @Test func aDamagedFileIsRemovedAndCanBeStoredAgain() async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            try Data("broken".utf8).write(to: try #require(files(in: folder).first))
            #expect(try await text("a", in: cache) == nil)
            #expect(files(in: folder).isEmpty)

            await cache.update(try key("a"), with: answer("two"), until: Self.later, now: Self.now)
            #expect(try await text("a", in: cache) == "two")
        }
    }

    @Test func aFileOfAnotherKeyIsNotUsed() async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            let file: URL = try #require(files(in: folder).first)
            await cache.update(try key("b"), with: answer("two"), until: Self.later, now: Self.now)
            let other: URL = try #require(files(in: folder).first(where: { $0.lastPathComponent != file.lastPathComponent }))
            try Data(contentsOf: file).write(to: other)

            #expect(try await text("b", in: cache) == nil)
            #expect(try await text("a", in: cache) == "one")
        }
    }

    @Test func aDeletedFolderIsMadeAgain() async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            try FileManager.default.removeItem(at: folder)
            #expect(try await text("a", in: cache) == nil)

            await cache.update(try key("a"), with: answer("two"), until: Self.later, now: Self.now)
            #expect(try await text("a", in: cache) == "two")
        }
    }

    @Test func aFolderThatCannotBeWrittenTurnsTheCacheOff() async throws {
        try await open { cache, folder in
            try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: folder)
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            #expect(try await text("a", in: cache) == nil)

            try FileManager.default.removeItem(at: folder)
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            #expect(files(in: folder).isEmpty)
        }
    }

    @Test func anAnswerThatCannotBeRemovedIsNotUsed() async throws {
        try await open { cache, folder in
            await cache.update(try key("a"), with: answer("one"), until: Self.later, now: Self.now)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
            await cache.update(try key("a"), with: answer("two"), until: nil, now: Self.now)
            #expect(try await text("a", in: cache) == nil)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        }
    }

    // MARK: - Private data

    @Test func onlyTheUserCanOpenTheFolder() async throws {
        try await open { cache, folder in
            await cache.update(try key("secret"), with: answer("one"), until: Self.later, now: Self.now)
            let permissions: Any? = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions]
            #expect(permissions as? Int == 0o700)
            #expect(files(in: folder).allSatisfy({ !$0.lastPathComponent.contains("secret") }))
        }
    }
}
