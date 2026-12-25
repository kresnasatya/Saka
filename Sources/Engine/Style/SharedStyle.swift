// MARK: - SharedStyle

final class SharedStyle {
    static let initial: SharedStyle = SharedStyle(.initial)

    let value: ComputedStyle

    init(_ value: ComputedStyle) {
        self.value = value
    }
}
