import Foundation

// MARK: - TraceFile

struct TraceFile {
    private static let closing: String = "]}"

    private var handle: FileHandle?
    private var closingOffset: UInt64 = 0

    init(path: String, firstEvents: String) {
        let directory: URL = URL(fileURLWithPath: path).deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = FileManager.default.createFile(atPath: path, contents: nil)
        handle = FileHandle(forUpdatingAtPath: path)
        try? handle?.truncate(atOffset: 0)
        write("{\"traceEvents\": [" + firstEvents)
    }

    mutating func append(_ event: String) {
        write(", " + event)
    }

    mutating func close() {
        try? handle?.close()
        handle = nil
    }

    private mutating func write(_ events: String) {
        guard let handle: FileHandle else { return }
        do {
            try handle.seek(toOffset: closingOffset)
            try handle.write(contentsOf: Data((events + Self.closing).utf8))
            closingOffset += UInt64(events.utf8.count)
        } catch {
            return
        }
    }
}
