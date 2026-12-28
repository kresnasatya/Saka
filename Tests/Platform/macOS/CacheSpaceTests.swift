import Foundation
import Testing

@testable import Engine
@testable import Platform

@Suite struct CacheSpaceTests {
    @Test func theSpaceOfTheVolumeIsKnown() throws {
        let home: URL = URL(fileURLWithPath: NSHomeDirectory())
        let space: Int = try #require(PlatformServices.backend.availableCacheSpace(at: home))
        let free: Int = try #require(home.resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity)
        #expect((0...free).contains(space))
        #expect(PlatformServices.backend.availableCacheSpace(at: URL(fileURLWithPath: "/missing/folder")) == nil)
    }

    @Test func onlyWhatTheSystemCacheLeftBehindIsRemoved() throws {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("system-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        for folder: String in ["fsCachedData", "Responses"] {
            try FileManager.default.createDirectory(at: directory.appendingPathComponent(folder), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: directory.appendingPathComponent(folder).appendingPathComponent("file"))
        }
        for file: String in ["Cache.db", "Cache.db-shm", "Cache.db-wal", "other.db"] {
            try Data("x".utf8).write(to: directory.appendingPathComponent(file))
        }

        NativePlatform.removeSystemCache(in: directory)
        NativePlatform.removeSystemCache(in: directory)

        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted() == ["Responses", "other.db"])
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("Responses/file").path))
    }
}
