import Foundation

// MARK: - AutoMargins

struct AutoMargins: OptionSet, Hashable {
    let rawValue: UInt8

    static let top: AutoMargins = AutoMargins(rawValue: 1)
    static let right: AutoMargins = AutoMargins(rawValue: 2)
    static let bottom: AutoMargins = AutoMargins(rawValue: 4)
    static let left: AutoMargins = AutoMargins(rawValue: 8)

    var horizontal: AutoMarginPair { AutoMarginPair(start: contains(.left), end: contains(.right)) }
    var vertical: AutoMarginPair { AutoMarginPair(start: contains(.top), end: contains(.bottom)) }
}

// MARK: - AutoMarginPair

struct AutoMarginPair: Equatable {
    let start: Bool
    let end: Bool

    static let none: AutoMarginPair = AutoMarginPair(start: false, end: false)

    // CSS 2.1 §10.3.3: two auto margins get equal values, and a single one gets all of the space.
    func startShare(of space: CGFloat) -> CGFloat {
        guard start else { return 0 }
        return end ? space / 2 : space
    }

    func share(of space: CGFloat, fromEnd: Bool) -> CGFloat {
        return fromEnd ? AutoMarginPair(start: end, end: start).startShare(of: space) : startShare(of: space)
    }
}
