import Foundation

// MARK: - DocumentID

public struct DocumentID: Hashable, Sendable {
    let raw: UInt32
}

extension DocumentID {
    private static let counter: DocumentCounter = DocumentCounter()

    static func make() -> DocumentID {
        return DocumentID(raw: counter.next())
    }
}

// MARK: - DocumentCounter

private final class DocumentCounter: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var last: UInt32 = 0

    func next() -> UInt32 {
        return lock.withLock({
            last += 1
            return last
        })
    }
}
