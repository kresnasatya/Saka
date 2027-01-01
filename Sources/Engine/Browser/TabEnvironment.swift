// MARK: - TabEnvironment

// What a page hands its work to: the lane that shows frames and the trace it writes.
struct TabEnvironment: Sendable, Equatable {
    let lane: FrameLane
    let measure: MeasureTime

    static func == (left: TabEnvironment, right: TabEnvironment) -> Bool {
        return left.lane === right.lane && left.measure === right.measure
    }
}
