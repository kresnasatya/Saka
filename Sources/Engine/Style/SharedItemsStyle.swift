// MARK: - SharedItemsStyle

final class SharedItemsStyle: Hashable, Sendable {
    let value: ItemsStyle

    init(_ value: ItemsStyle) {
        self.value = value
    }

    static func == (left: SharedItemsStyle, right: SharedItemsStyle) -> Bool {
        return left === right || left.value == right.value
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(value)
    }
}
