import Foundation

// MARK: - StyleAnimation

struct StyleAnimation {
    let property: StyleProperty
    let range: AnimationRange
    let pace: AnimationPace
    private var progress: Progress = Progress()

    private struct Progress {
        var start: TimeInterval?
        var showsEnd: Bool = false
    }

    var start: TimeInterval? { progress.start }

    init?(property: StyleProperty, range: AnimationRange, pace: AnimationPace) {
        guard range.value(at: 0) != nil else { return nil }
        self.property = property
        self.range = range
        self.pace = pace
    }

    func value(at time: TimeInterval) -> AnimatedValue? {
        let total: Double = Double(pace.timing.totalFrames)
        guard total > 0 else { return nil }
        let passed: Double = frames(until: time)
        let round: Double = pace.repetition == .once ? 0 : max(0, (passed / total).rounded(.up) - 1)
        let part: Double = min(1, (passed - round * total) / total)
        let isReversed: Bool = pace.repetition == .alternate && round.truncatingRemainder(dividingBy: 2) == 1
        return (isReversed ? range.reversed : range).value(at: pace.timing.easing.apply(part))
    }

    func hasEnded(at time: TimeInterval) -> Bool {
        return pace.repetition == .once && frames(until: time) >= Double(pace.timing.totalFrames)
    }

    mutating func begin(at time: TimeInterval) {
        progress.start = time
    }

    mutating func advance(to time: TimeInterval) -> AnimatedValue? {
        guard !progress.showsEnd else { return nil }
        if progress.start == nil { progress.start = time - secondsPerFrame }
        progress.showsEnd = hasEnded(at: time)
        return value(at: time)
    }

    private func frames(until time: TimeInterval) -> Double {
        let passed: Double = max(0, (time - (progress.start ?? time)) / secondsPerFrame)
        let whole: Double = passed.rounded()
        return abs(passed - whole) < 0.001 ? whole : passed
    }
}

// MARK: - Keyframes

extension StyleAnimation {
    static func make(frames: [Keyframe], pace: AnimationPace) -> [StyleAnimation] {
        guard let from: Keyframe = frames.first(where: { $0.offset == 0.0 }),
            let to: Keyframe = frames.first(where: { $0.offset == 1.0 })
        else { return [] }

        return from.body.compactMap({ (name: String, old: String) -> StyleAnimation? in
            guard let new: String = to.body[name], new != old,
                let property: StyleProperty = StyleProperty(cssName: name),
                let start: AnimatedValue = AnimatedValue(css: old, property: property),
                let end: AnimatedValue = AnimatedValue(css: new, property: property)
            else { return nil }
            return StyleAnimation(property: property, range: AnimationRange(from: start, to: end), pace: pace)
        })
    }
}
