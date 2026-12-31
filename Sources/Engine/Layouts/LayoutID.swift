import Foundation

struct LayoutID: Hashable, Sendable {
    let raw: UInt32
}

extension LayoutID {
    init(index: Int) {
        self.raw = UInt32(index)
    }

    var index: Int { return Int(raw) }
}
