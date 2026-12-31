import Foundation

public struct NodeID: Hashable, Sendable {
    let raw: UInt32
}

extension NodeID {
    init(index: Int) {
        self.raw = UInt32(index)
    }

    var index: Int { return Int(raw) }
}
