import Foundation
import Testing

@testable import Engine

@Suite struct EmptyCacheTests {
    private func open(_ check: (ResponseCache, URL) async throws -> Void) async throws {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("empty-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache: ResponseCache = ResponseCache(memory: MemoryCache(budget: .memory))
        await cache.persist(in: directory)
        try await check(cache, directory.appendingPathComponent("Responses"))
    }

    private func key(_ name: String = "a") throws -> CacheKey {
        return try #require(CacheKey(WebURL("https://a.example/\(name).css"), by: .user))
    }

    private func answer(_ size: Int = 10) -> CacheResponse {
        return CacheResponse(status: 200, headers: ["content-type": "text/css"], body: Data(count: size))
    }

    private func store(_ name: String = "a", in cache: ResponseCache, size: Int = 10) async throws {
        await cache.finish(await cache.begin(try key(name)), with: answer(size), until: Date() + 600)
    }

    private func files(in folder: URL) -> [String] {
        return (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    @Test func nothingIsLeftInMemoryOrOnTheDisk() async throws {
        try await open { cache, folder in
            for name: String in ["a", "b", "c"] { try await store(name, in: cache) }
            await cache.finishWrites()
            #expect(files(in: folder).count == 3)

            #expect(await cache.empty())

            #expect(files(in: folder).isEmpty)
            for name: String in ["a", "b", "c"] { #expect(await cache.get(try key(name)) == nil) }
        }
    }

    @Test func theCacheWorksAgainAfterwards() async throws {
        try await open { cache, folder in
            try await store(in: cache)
            #expect(await cache.empty())
            try await store(in: cache)
            await cache.finishWrites()
            #expect(files(in: folder).count == 1)
            await cache.adapt(to: .critical)
            #expect(await cache.get(try key()) != nil)
        }
    }

    @Test func emptyingAnEmptyCacheWorks() async throws {
        try await open { cache, _ in
            #expect(await cache.empty())
            #expect(await cache.empty())
        }
        #expect(await ResponseCache(memory: MemoryCache(budget: .memory)).empty())
    }

    // MARK: - While something is going on

    @Test func filesThatAreStillWaitingToBeWrittenDoNotComeBack() async throws {
        try await open { cache, folder in
            for round: Int in 0..<20 {
                for name: Int in 0..<10 { try await store("\(round)-\(name)", in: cache, size: 20_000) }
                #expect(await cache.empty())
                await cache.finishWrites()
                #expect(files(in: folder).isEmpty)
            }
        }
    }

    @Test func aDownloadThatStartedBeforeIsNotKept() async throws {
        try await open { cache, folder in
            let before: RequestOrder.Ticket = await cache.begin(try key())
            #expect(await cache.empty())
            await cache.finish(before, with: answer(), until: Date() + 600)
            await cache.finishWrites()

            #expect(await cache.get(try key()) == nil)
            #expect(files(in: folder).isEmpty)
        }
    }

    @Test func aFileThatIsBeingReadDoesNotComeBackIntoMemory() async throws {
        try await open { cache, _ in
            for round: Int in 0..<50 {
                try await store("\(round)", in: cache, size: 200_000)
                await cache.finishWrites()
                await cache.adapt(to: .critical)
                let key: CacheKey = try key("\(round)")
                async let reading: CacheResponse? = cache.get(key)
                #expect(await cache.empty())
                _ = await reading
                #expect(await cache.get(key) == nil)
            }
        }
    }

    @Test func filesFromTheLastTimeAreNotCountedWhenTheyWereDeletedWhileReadingTheFolder() async throws {
        let folder: URL = FileManager.default.temporaryDirectory.appendingPathComponent("empty-read-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let old: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: .disk(available: 1_000_000_000))
        for name: Int in 0..<200 { await old.update(try key("\(name)"), with: answer(), until: Date() + 600) }

        let cache: DiskCache = DiskCache(folder: DiskCacheFolder(address: folder), budget: .disk(available: 1_000_000_000))
        async let reading: Void = cache.readFolder()
        try await Task.sleep(nanoseconds: 2_000_000)
        #expect(await cache.empty())
        await reading

        #expect(await cache.size == 0)
        #expect(files(in: folder).isEmpty)
    }

    // MARK: - Failing

    @Test func aFolderThatCannotBeDeletedIsReportedAndNotUsed() async throws {
        try await open { cache, folder in
            try await store(in: cache)
            await cache.finishWrites()
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
            #expect(await cache.empty() == false)
            #expect(await cache.get(try key()) == nil)

            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            #expect(await cache.empty())
            try await store(in: cache)
            await cache.finishWrites()
            #expect(files(in: folder).count == 1)
        }
    }
}
