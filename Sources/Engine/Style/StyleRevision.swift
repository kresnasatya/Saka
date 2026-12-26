// MARK: - StyleRevision

@MainActor
struct StyleRevision {
    private(set) var value: UInt64 = 0
    let epoch: StyleEpoch

    init(epoch: StyleEpoch) {
        self.epoch = epoch
    }

    mutating func bump() {
        value &+= 1
        epoch.bump()
    }
}
