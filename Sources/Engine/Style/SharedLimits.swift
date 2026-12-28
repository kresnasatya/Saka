// MARK: - SharedLimits

final class SharedLimits: Hashable, Sendable {
    let value: BoxStyle.Size.Limits

    init(_ value: BoxStyle.Size.Limits) {
        self.value = value
    }

    static func == (left: SharedLimits, right: SharedLimits) -> Bool {
        return left === right || left.value == right.value
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(value)
    }
}
