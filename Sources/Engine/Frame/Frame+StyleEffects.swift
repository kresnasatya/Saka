import Foundation

// MARK: - Frame style effects

extension Frame {
    func applyStyleEffects(_ effects: StyleEffects) -> Bool {
        var layoutChanged: Bool = effects.changes.kinds.contains(.layout)
        let animationsBefore: Int = animationCount(of: effects.applied)
        applyChanges(effects.changes)
        for start: TransitionStart in effects.animations.transitions {
            _ = dom.addAnimation(start.animation, key: .property(start.animation.property), of: start.node)
        }
        browser?.measure.start("BrowserTab.style.keyframes")
        if startKeyframes(effects.animations.keyframes) { layoutChanged = true }
        browser?.measure.stop("BrowserTab.style.keyframes")

        state.runtime.animation.activeCount += animationCount(of: effects.applied) - animationsBefore

        browser?.measure.start("BrowserTab.style.visited")
        checkVisited(effects.resources.links)
        browser?.measure.stop("BrowserTab.style.visited")

        loadBackgroundImages(effects.resources.backgrounds)
        return layoutChanged
    }

    private func animationCount(of nodes: [NodeID]) -> Int {
        return nodes.reduce(0) { $0 + dom.animations(of: $1).count }
    }

    private func applyChanges(_ changes: StyleChanges) {
        var fontChangesByTag: [String: Int] = [:]
        for change: FontSizeChange in changes.fontSizes {
            StyleDiagnostics.fontChange(node: dom.ref(change.node), from: change.from, to: change.to)
            fontChangesByTag[change.tag, default: 0] += 1
        }
        if changes.kinds.contains(.structure) { markStructureChanged() }
        for id: NodeID in changes.contentVisibility { LayoutInvalidation.childrenChanged(dom.ref(id)) }
        for note: TransformNote in changes.transforms { noteTransform(note.node, hasTransform: note.hasTransform) }
        for (tag, count) in fontChangesByTag {
            browser?.measure.counter("style.font-size.changed.\(tag)", ["count": count])
        }
        if changes.kinds.contains(.paint) {
            state.display.paint.isNeeded = true
        }
    }

    private func startKeyframes(_ runs: [KeyframeRun]) -> Bool {
        var layoutChanged: Bool = false
        for run: KeyframeRun in runs {
            guard let frames: [Keyframe] = keyframes(run.playback.name, for: run.node) else { continue }
            for animation: StyleAnimation in StyleAnimation.make(frames: frames, pace: run.playback.pace) {
                let property: StyleProperty = animation.property
                let key: AnimationKey = .keyframes(run.playback.name, property)
                if dom.animations(of: run.node)[key] == nil {
                    _ = dom.addAnimation(animation, key: key, of: run.node)
                    dom.set(animation.range.from, for: property, of: run.node)
                    state.display.paint.isNeeded = true
                } else if let current: AnimatedValue = run.old.value(for: property) {
                    dom.set(current, for: property, of: run.node)
                }
            }
            if dom[marks: run.node].hasLayoutChanges { layoutChanged = true }
        }
        return layoutChanged
    }

    private func checkVisited(_ links: [StyleLink]) {
        for link: StyleLink in links {
            let isVisited: Bool = tab?.hasVisited(baseURL.resolve(link.href).toString()) == true
            guard isVisited != dom.element(link.node)?.slots.isVisitedLink else { continue }
            dom.setVisitedLink(isVisited, of: link.node)
            dom[style: link.node].noteRepaint()
            state.display.paint.isNeeded = true
        }
    }
}
