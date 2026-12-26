import Foundation

// MARK: - TrackSize

/// CSS Grid 1 §7.2.1: the smallest and the largest size of a column. A flexible size has an
/// automatic minimum, and every other single value stands for both.
struct TrackSize: Hashable {
    let minimum: Breadth
    let maximum: Breadth

    static let auto: TrackSize = TrackSize(.auto)

    init(minimum: Breadth, maximum: Breadth) {
        self.minimum = minimum
        self.maximum = maximum
    }

    init(_ breadth: Breadth) {
        if case .fraction = breadth {
            self.minimum = .auto
        } else {
            self.minimum = breadth
        }
        self.maximum = breadth
    }
}

// MARK: - Breadth

extension TrackSize {
    enum Breadth: Hashable {
        case length(Length)
        case fraction(CGFloat)
        case auto
        case minContent
        case maxContent
    }
}
