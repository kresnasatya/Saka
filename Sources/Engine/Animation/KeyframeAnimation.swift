struct KeyframeRange {
    let from: AnimatedValue
    let to: AnimatedValue
}

class KeyframeAnimation: Animation {
    let range: KeyframeRange
    private let playback: KeyframePlayback
    private var inner: any Animation
    private var reversed: Bool = false

    var animatedProperty: StyleProperty { inner.animatedProperty }

    init?(animatedProperty: StyleProperty, range: KeyframeRange, playback: KeyframePlayback) {
        guard let inner: any Animation = StyleTransitions.makeAnimation(
            property: animatedProperty, oldValue: range.from, newValue: range.to, timing: playback.timing
        ) else { return nil }
        self.range = range
        self.playback = playback
        self.inner = inner
    }

    func nextValue() -> AnimatedValue? {
        if let value: AnimatedValue = inner.nextValue() { return value }
        guard playback.infinite else { return nil }

        if playback.alternate { reversed.toggle() }
        inner = StyleTransitions.makeAnimation(
            property: animatedProperty,
            oldValue: reversed ? range.to : range.from,
            newValue: reversed ? range.from : range.to,
            timing: playback.timing
        ) ?? inner
        return inner.nextValue()
    }
}

extension KeyframeAnimation {
    static func make(frames: [Keyframe], playback: KeyframePlayback) -> [KeyframeAnimation] {
        guard let from: Keyframe = frames.first(where: { $0.offset == 0.0 }),
            let to: Keyframe = frames.first(where: { $0.offset == 1.0 })
        else { return [] }

        return from.body.compactMap({ (name: String, old: String) -> KeyframeAnimation? in
            guard let new: String = to.body[name], new != old,
                let property: StyleProperty = StyleProperty(cssName: name),
                let start: AnimatedValue = AnimatedValue(css: old, property: property),
                let end: AnimatedValue = AnimatedValue(css: new, property: property)
            else { return nil }
            return KeyframeAnimation(animatedProperty: property, range: KeyframeRange(from: start, to: end), playback: playback)
        })
    }
}
