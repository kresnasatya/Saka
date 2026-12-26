// MARK: - StyleEpoch

@MainActor
final class StyleEpoch {
    private(set) var value: UInt64 = 0

    func bump() {
        value &+= 1
    }
}
