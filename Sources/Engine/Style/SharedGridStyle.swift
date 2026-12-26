// MARK: - SharedGridStyle

final class SharedGridStyle: Hashable, Sendable {
    let value: GridStyle

    init(_ value: GridStyle) {
        self.value = value
    }

    static func == (left: SharedGridStyle, right: SharedGridStyle) -> Bool {
        return left === right || left.value == right.value
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(value)
    }
}
