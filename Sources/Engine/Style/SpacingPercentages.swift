import Foundation

// MARK: - SpacingPercentages

// CSS 2.1 §8.3 and §8.4
struct SpacingPercentages: Hashable, Sendable {
    let margin: EdgeInsets
    let padding: EdgeInsets

    static let none: SpacingPercentages = SpacingPercentages(margin: .zero, padding: .zero)
}

// MARK: - SharedSpacingPercentages

final class SharedSpacingPercentages: Hashable, Sendable {
    let value: SpacingPercentages

    init(_ value: SpacingPercentages) {
        self.value = value
    }

    static func == (left: SharedSpacingPercentages, right: SharedSpacingPercentages) -> Bool {
        return left === right || left.value == right.value
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(value)
    }
}
