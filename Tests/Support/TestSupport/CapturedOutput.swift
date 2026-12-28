import Foundation

// MARK: - CapturedOutput

final class CapturedOutput: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var texts: [String] = []

    var lines: [String] { lock.withLock({ texts }) }

    func add(_ line: String) {
        lock.withLock({ texts.append(line) })
    }
}
