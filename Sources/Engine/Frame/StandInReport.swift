// MARK: - StandInReport

struct StandInReport {
    var cursor: CursorKind?
    var hovered: Bool = false
    var started: [StandInStart] = []

    mutating func merge(_ other: StandInReport) {
        cursor = other.cursor ?? cursor
        hovered = hovered || other.hovered
        started += other.started
    }
}
