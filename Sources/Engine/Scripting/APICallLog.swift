import Foundation

// MARK: - APICallLog

final class APICallLog {
    static let isEnabled: Bool = ProcessInfo.processInfo.environment["SAKA_API_CALL_LOG"] == "1"

    private static let lineLimit: Int = 200_000
    private static let startedAt: Date = Date()
    private static let pages: PageCounter = PageCounter()
    private static let file: FileHandle? = {
        FileManager.default.createFile(atPath: "api-calls.log", contents: nil)
        return FileHandle(forWritingAtPath: "api-calls.log")
    }()

    private let output: (String) -> Void
    private var last: String = ""
    private var repeats: Int = 0
    private var lineCount: Int = 0

    init(output: @escaping (String) -> Void) {
        self.output = output
    }

    static func ifEnabled(page: String) -> APICallLog? {
        guard isEnabled else { return nil }
        let number: Int = nextPageNumber()
        let log: APICallLog = APICallLog(output: { (line: String) -> Void in
            let time: String = String(format: "%9.3f", Date().timeIntervalSince(startedAt))
            file?.write(Data("\(time) #\(number) \(line)\n".utf8))
        })
        log.output("page \(page)")
        return log
    }

    static func nextPageNumber() -> Int {
        return pages.next()
    }

    func note(_ line: String) {
        if line == last {
            repeats += 1
            return
        }
        if repeats > 0 { write("(the same \(repeats) more times)") }
        last = line
        repeats = 0
        write(line)
    }

    private func write(_ line: String) {
        guard lineCount < Self.lineLimit else { return }
        lineCount += 1
        output(line)
    }
}

// MARK: - PageCounter

private final class PageCounter: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var last: Int = 0

    func next() -> Int {
        return lock.withLock({
            last += 1
            return last
        })
    }
}
