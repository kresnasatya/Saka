import Foundation
import Testing

@Suite struct EngineIndependenceTests {
    @Test func engineSourcesDependOnNoSystem() throws {
        let files: [URL] = try Self.engineSources()
        try #require(!files.isEmpty)

        for file: URL in files {
            let source: String = try String(contentsOf: file, encoding: .utf8)
            for line: String in Self.systemDependencies(in: source) {
                Issue.record("\(file.lastPathComponent): move \"\(line)\" to Sources/Platform")
            }
        }
    }

    @Test(arguments: [
        "import CoreGraphics",
        "    import AppKit",
        "@preconcurrency import QuartzCore",
        "public import Metal",
        "import struct CoreGraphics.CGRect",
        "import Foundation.NSURL; import AppKit",
        "#if canImport(CoreGraphics)",
        "#if DEBUG && canImport(AppKit)",
        "#elseif !os(Linux)",
        "# if os(macOS)",
    ])
    func systemDependencyIsFound(line: String) {
        #expect(Self.systemDependencies(in: "import Foundation\n\(line)\n").count == 1)
    }

    @Test(arguments: [
        "import Foundation",
        "import struct Foundation.URL",
        "#if DEBUG",
        "let important: Int = 1",
        "let photos: [String] = photos(at: path)",
    ])
    func ordinaryLineIsAccepted(line: String) {
        #expect(Self.systemDependencies(in: line).isEmpty)
    }

    private static func systemDependencies(in source: String) -> [String] {
        source.components(separatedBy: .newlines)
            .map({ (line: String) -> String in line.trimmingCharacters(in: .whitespaces) })
            .filter({ (line: String) -> Bool in checksSystem(line) || importsSystemModule(line) })
    }

    private static func checksSystem(_ line: String) -> Bool {
        line.range(of: #"^#\s*(if|elseif)\b.*\b(canImport|os)\s*\("#, options: .regularExpression) != nil
    }

    private static func importsSystemModule(_ line: String) -> Bool {
        line.components(separatedBy: ";").contains(where: { (statement: String) -> Bool in
            let words: [String] = statement.split(separator: " ").map(String.init)
            guard let keyword: Int = words.firstIndex(of: "import"),
                words[..<keyword].allSatisfy({ $0.hasPrefix("@") || accessLevels.contains($0) }),
                let module: String = words[(keyword + 1)...].first(where: { !importKinds.contains($0) })
            else { return false }
            return module.prefix(while: { $0 != "." }) != "Foundation"
        })
    }

    private static let accessLevels: Set<String> = ["public", "package", "internal", "fileprivate", "private"]
    private static let importKinds: Set<String> = ["struct", "class", "enum", "protocol", "typealias", "func", "let", "var"]

    private static func engineSources() throws -> [URL] {
        let root: URL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let engine: URL = root.appendingPathComponent("Sources/Engine")
        let found: FileManager.DirectoryEnumerator = try #require(
            FileManager.default.enumerator(at: engine, includingPropertiesForKeys: nil)
        )
        return found.compactMap({ $0 as? URL }).filter({ $0.pathExtension == "swift" })
    }
}
