import Foundation
import Testing

@testable import Engine

@Suite struct RuntimeScriptsTests {
    @Test func everyScriptInTheBundleIsListedOnceAndCanBeRead() throws {
        let files: [URL] = try #require(EngineResources.bundle.urls(forResourcesWithExtension: "js", subdirectory: nil))
        let listed: [String] = RuntimeScripts.shared + RuntimeScripts.page + RuntimeScripts.worker + RuntimeScripts.logs

        #expect(listed.sorted() == files.map({ (file: URL) -> String in file.deletingPathExtension().lastPathComponent }).sorted())
        for file: URL in files {
            let name: String = file.deletingPathExtension().lastPathComponent
            #expect(try RuntimeScripts.source(of: name) == String(contentsOf: file, encoding: .utf8), "\(name)")
        }
    }
}
