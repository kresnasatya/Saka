// MARK: - StyleAnimation

struct StyleAnimation {
    let property: StyleProperty
    let range: AnimationRange
    let pace: AnimationPace
    private var progress: Progress = Progress()

    private struct Progress {
        var frame: Int = 0
        var isReversed: Bool = false
    }

    init?(property: StyleProperty, range: AnimationRange, pace: AnimationPace) {
        guard range.value(at: 0) != nil else { return nil }
        self.property = property
        self.range = range
        self.pace = pace
    }

    mutating func nextValue() -> AnimatedValue? {
        if progress.frame >= pace.timing.totalFrames {
            guard pace.repetition != .once, pace.timing.totalFrames > 0 else { return nil }
            progress.frame = 0
            if pace.repetition == .alternate { progress.isReversed.toggle() }
        }
        progress.frame += 1
        let part: Double = Double(progress.frame) / Double(pace.timing.totalFrames)
        let current: AnimationRange = progress.isReversed ? range.reversed : range
        return current.value(at: pace.timing.easing.apply(part))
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
