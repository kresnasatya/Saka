import Foundation

// MARK: - TrackList

struct TrackList: Hashable {
    var tracks: [TrackSize]
    var repetition: Repetition?

    static let none: TrackList = TrackList(tracks: [], repetition: nil)
}

// MARK: - Repetition

extension TrackList {
    /// CSS Grid 1 §7.2.3.2: `auto-fill` and `auto-fit`. The repeated tracks go before the track at `index`.
    struct Repetition: Hashable {
        let index: Int
        let tracks: [TrackSize]
        let dropsEmpty: Bool
    }
}
