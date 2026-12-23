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

    private static func eventNames(at path: String) throws -> [String] {
        let data: Data = try Data(contentsOf: URL(fileURLWithPath: path))
        let root: [String: Any] = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let events: [[String: Any]] = try #require(root["traceEvents"] as? [[String: Any]])
        return events.compactMap({ $0["name"] as? String })
    }
}
