import Foundation

// MARK: - LaneOutput

struct LaneOutput {
    var onPresent: (@Sendable (PresentedFrame) -> Void)?
    var onFinish: (@Sendable (FinishedFrame) -> Void)?
    var numbers: FrameNumbers = FrameNumbers()
    var pace: FramePace = FramePace()
}

// MARK: - FrameNumbers

struct FrameNumbers {
    var frame: Int = 0
    var content: Int = 0
    var sequence: Int = 0
    var unread: Int = 0
}

// MARK: - FramePace

struct FramePace {
    private static let historySize: Int = 5

    private var start: Date?
    private var recent: [TimeInterval] = []
    private(set) var estimate: TimeInterval = secondsPerFrame

    mutating func begin() {
        start = Date()
    }

    mutating func takeStart() -> Date? {
        defer { start = nil }
        return start
    }

    mutating func end(startedAt start: Date) {
        recent.append(Date().timeIntervalSince(start))
        if recent.count > Self.historySize { recent.removeFirst() }
        estimate = max(recent.reduce(0, +) / Double(recent.count), secondsPerFrame)
    }
}
