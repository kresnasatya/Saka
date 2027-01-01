import Foundation

// MARK: - StyleEffects

struct StyleEffects {
    private(set) var applied: [NodeID] = []
    private(set) var changes: StyleChanges = StyleChanges()
    private(set) var animations: StyleAnimationStarts = StyleAnimationStarts()
    private(set) var resources: StyleResources = StyleResources()

    init() {}

    init(_ result: inout StyleResult, snapshot: StyleSnapshot, watches: StyleWatches) {
        applied = result.applied.nodes
        for (position, id): (Int, NodeID) in applied.enumerated() {
            let new: ComputedStyle = result.computed(at: id.index)
            let old: ComputedStyle = result.applied.oldStyle(at: position, new: new)
            note(old: old, new: new, of: id, in: snapshot, marks: result.marks[id.index])
            let started: Bool = startTransitions(old: old, new: new, transition: result.unknownValue("transition", at: id.index), of: id, in: &result)
            let current: ComputedStyle = started ? result.computed(at: id.index) : new
            changes.transforms.append(TransformNote(node: id, hasTransform: current.visual.effects.translation != nil))
            if let context: KeyframeContext = watches.keyframes {
                startKeyframes(of: id, at: position, current: current, context: context, snapshot: snapshot, in: &result)
            }
            collectResources(of: id, in: snapshot, style: current, watches: watches)
        }
    }

    private mutating func note(
        old: ComputedStyle,
        new: ComputedStyle,
        of id: NodeID,
        in snapshot: StyleSnapshot,
        marks: StyleMarks
    ) {
        if old.text.font.size != new.text.font.size {
            let tag: String = snapshot.nodes[id.index]?.content.tag ?? "text"
            changes.fontSizes.append(FontSizeChange(node: id, tag: tag, from: old.text.font.size, to: new.text.font.size))
        }
        if StyleChanges.paintStyleChanged(old: old, new: new) { changes.kinds.insert(.paint) }
        if marks.hasLayoutChanges { changes.kinds.insert(.layout) }
        if old.layout.display != new.layout.display || old.layout.overflow != new.layout.overflow {
            changes.kinds.insert(.structure)
        }
        if old.layout.contentVisibility != new.layout.contentVisibility { changes.contentVisibility.append(id) }
    }

    private mutating func startTransitions(
        old: ComputedStyle,
        new: ComputedStyle,
        transition: String?,
        of id: NodeID,
        in result: inout StyleResult
    ) -> Bool {
        let starts: [StyleProperty: StyleAnimation] = StyleTransitions.starts(old: old, new: new, transition: transition)
        for (property, animation): (StyleProperty, StyleAnimation) in starts {
            result.set(animation.range.from, for: property, at: id.index)
            animations.transitions.append(TransitionStart(node: id, animation: animation))
        }
        return !starts.isEmpty
    }

    private mutating func startKeyframes(
        of id: NodeID,
        at position: Int,
        current: ComputedStyle,
        context: KeyframeContext,
        snapshot: StyleSnapshot,
        in result: inout StyleResult
    ) {
        guard let declaration: String = result.unknownValue("animation", at: id.index),
            let playback: KeyframePlayback = KeyframePlayback.parse(declaration),
            let frames: [Keyframe] = context.sheets.frames(named: playback.name, for: id.index, in: snapshot)
        else { return }
        let old: ComputedStyle = result.applied.oldStyle(at: position, new: current)
        let running: [AnimationKey: StyleAnimation] = context.running[id]
        for animation: StyleAnimation in StyleAnimation.make(frames: frames, pace: playback.pace) {
            let property: StyleProperty = animation.property
            let key: AnimationKey = .keyframes(playback.name, property)
            if running[key] == nil {
                animations.keyframes.append(KeyframeStart(node: id, key: key, animation: animation))
                result.set(animation.range.from, for: property, at: id.index)
                changes.kinds.insert(.paint)
            } else if let value: AnimatedValue = old.value(for: property) {
                result.set(value, for: property, at: id.index)
            }
        }
        if result.marks[id.index].hasLayoutChanges { changes.kinds.insert(.layout) }
    }

    private mutating func collectResources(of id: NodeID, in snapshot: StyleSnapshot, style: ComputedStyle, watches: StyleWatches) {
        guard snapshot.isElement(id.index) else { return }
        if let image: String = style.visual.background.image {
            resources.backgrounds.append(StyleBackground(node: id, image: image))
        }
        guard watches.links else { return }
        guard snapshot.nodes[id.index]?.content.tag == "a", let href: String = snapshot.nodes[id.index]?.content.attributes["href"] else { return }
        resources.links.append(StyleLink(node: id, href: href))
    }
}
