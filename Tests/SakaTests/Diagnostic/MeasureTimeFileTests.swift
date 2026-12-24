import Foundation
import Testing

@testable import Engine

@Suite struct MeasureTimeFileTests {
    @Test func missingFoldersAreCreated() throws {
        let root: URL = FileManager.default.temporaryDirectory.appendingPathComponent("trace-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let file: URL = root.appendingPathComponent("a b/deep/run.trace")

        let measure: MeasureTime = MeasureTime(path: file.path)
        measure.span("work", { })
        measure.close()

        #expect(try Self.eventNames(at: file.path).contains("work"))
    }

    @Test func nameWithoutAFolderIsWrittenToTheCurrentOne() throws {
        let name: String = "trace-\(UUID().uuidString).trace"
        defer { try? FileManager.default.removeItem(atPath: name) }

        let measure: MeasureTime = MeasureTime(path: name)
        measure.span("work", { })
        measure.close()

        #expect(try Self.eventNames(at: name).contains("work"))
    }

    @Test func fileEmptiedBySomeoneElseDoesNotStopTheBrowser() throws {
        let path: String = NSTemporaryDirectory() + "trace-\(UUID().uuidString).trace"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let measure: MeasureTime = MeasureTime(path: path)
        let other: FileHandle = try #require(FileHandle(forWritingAtPath: path))
        try other.truncate(atOffset: 0)

        measure.span("work", { })
        measure.close()

        let written: Data = try Data(contentsOf: URL(fileURLWithPath: path))
        #expect(written.range(of: Data("work".utf8)) != nil)
    }

    @Test func workAfterClosingIsIgnored() throws {
        let path: String = NSTemporaryDirectory() + "trace-\(UUID().uuidString).trace"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let measure: MeasureTime = MeasureTime(path: path)
        measure.span("before", { })
        measure.close()

        measure.span("after", { })

        let names: [String] = try Self.eventNames(at: path)
        #expect(names.contains("before"))
        #expect(!names.contains("after"))
    }

    private static func eventNames(at path: String) throws -> [String] {
        let data: Data = try Data(contentsOf: URL(fileURLWithPath: path))
        let root: [String: Any] = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let events: [[String: Any]] = try #require(root["traceEvents"] as? [[String: Any]])
        return events.compactMap({ $0["name"] as? String })
    }
}
