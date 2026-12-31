@MainActor
enum StyleTransitions {
    static func diff(
        node: DOMRef,
        oldStyle: ComputedStyle,
        newStyle: ComputedStyle
    ) -> [StyleProperty: StyleAnimation] {
        var animations: [StyleProperty: StyleAnimation] = [:]
        let transitions: [String: FrameTiming] =
            FrameTiming.parse(node.style.unknownValue("transition") ?? "")
        for (property, timing) in transitions {
            guard let key = StyleProperty(cssName: property),
                let oldValue = oldStyle.value(for: key),
                let newValue = newStyle.value(for: key),
                oldValue != newValue,
                let animation: StyleAnimation = StyleAnimation(
                    property: key,
                    range: AnimationRange(from: oldValue, to: newValue),
                    pace: AnimationPace(timing: timing)
                )
            else { continue }
            animations[key] = animation
            node.dom[style: node.id].set(oldValue, for: key)
        }
        return animations
    }
}
