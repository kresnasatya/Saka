enum StyleTransitions {
    static func starts(
        old: ComputedStyle,
        new: ComputedStyle,
        transition: String?
    ) -> [StyleProperty: StyleAnimation] {
        var animations: [StyleProperty: StyleAnimation] = [:]
        let transitions: [String: FrameTiming] = FrameTiming.parse(transition ?? "")
        for (property, timing) in transitions {
            guard let key = StyleProperty(cssName: property),
                let oldValue = old.value(for: key),
                let newValue = new.value(for: key),
                oldValue != newValue,
                let animation: StyleAnimation = StyleAnimation(
                    property: key,
                    range: AnimationRange(from: oldValue, to: newValue),
                    pace: AnimationPace(timing: timing)
                )
            else { continue }
            animations[key] = animation
        }
        return animations
    }
}
