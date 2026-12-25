import Foundation

// MARK: - PageClock

struct PageClock {
    let timeOrigin: Double
    private let start: ContinuousClock.Instant

    // High Resolution Time §4 "time origin": the clock of a page starts with its navigation.
    init(startingAt begin: Date = Date()) {
        self.timeOrigin = Self.coarsened(begin.timeIntervalSince1970 * 1000)
        self.start = ContinuousClock.now - .seconds(max(0, Date().timeIntervalSince(begin)))
    }

    var milliseconds: Double {
        let elapsed: Duration = ContinuousClock.now - start
        return Self.coarsened(elapsed / Duration.milliseconds(1))
    }

    // High Resolution Time §4 "coarsen time": no page is cross-origin isolated in Saka, so the
    // resolution is 100 microseconds.
    private static func coarsened(_ milliseconds: Double) -> Double {
        return (milliseconds * 10).rounded(.down) / 10
    }
}
