import Foundation
import Testing

@testable import Engine

@Suite struct EngineResourcesTests {
    @Test(arguments: ["Saka_Engine.bundle", "Saka_Engine.resources"])
    func findsTheFolderNameOfEachPlatform(name: String) throws {
        let directory: URL = try Self.makeDirectory(containing: name)
        defer { try? FileManager.default.removeItem(at: directory) }

        let bundle: Bundle = try #require(EngineResources.locate(in: [directory]))

        #expect(bundle.bundleURL.lastPathComponent == name)
        #expect(bundle.url(forResource: "browser", withExtension: "css") != nil)
    }

    @Test func skipsDirectoriesWithoutResources() throws {
        let empty: URL = try Self.makeDirectory(containing: nil)
        let filled: URL = try Self.makeDirectory(containing: "Saka_Engine.resources")
        defer {
            try? FileManager.default.removeItem(at: empty)
            try? FileManager.default.removeItem(at: filled)
        }

        #expect(EngineResources.locate(in: [empty, filled]) != nil)
        #expect(EngineResources.locate(in: [empty]) == nil)
    }

    // MARK: - Helpers

    private static func makeDirectory(containing name: String?) throws -> URL {
        let directory: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent("engine-resources-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let name: String {
            let folder: URL = directory.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("html {}".utf8).write(to: folder.appendingPathComponent("browser.css"))
        }
        return directory
    }
}
