import Foundation

// MARK: - DocumentID

public struct DocumentID: Hashable, Sendable {
    let raw: UInt32
}

extension DocumentID {
    @MainActor private static var last: UInt32 = 0

    @MainActor
    static func make() -> DocumentID {
        last += 1
        return DocumentID(raw: last)
    }
}
