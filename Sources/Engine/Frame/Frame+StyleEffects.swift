import Foundation

// MARK: - Frame style effects

extension Frame {
    func applyStyleEffects(_ effects: StyleEffects) {
        let animationsBefore: Int = animationCount(of: effects.applied)
        applyChanges(effects.changes)
        for start: TransitionStart in effects.animations.transitions {
            let key: AnimationKey = .property(start.animation.property)
            _ = dom.addAnimation(continued(start.animation, key, of: start.node), key: key, of: start.node)
        }
        startKeyframes(effects.animations.keyframes)

        state.runtime.animation.activeCount += animationCount(of: effects.applied) - animationsBefore

        browser?.measure.start("BrowserTab.style.visited")
        checkVisited(effects.resources.links)
        browser?.measure.stop("BrowserTab.style.visited")

        loadBackgroundImages(effects.resources.backgrounds)
    }

    private func continued(_ animation: StyleAnimation, _ key: AnimationKey, of node: NodeID) -> StyleAnimation {
        guard let drawn: StyleAnimation = tab?.takeStandInStart(of: NodeKey(document: dom.id, node: node), key), drawn.range.to == animation.range.to else {
            return animation
        }
        return drawn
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
        for note: TransformNote in changes.transforms { noteTransform(note.node, hasTransform: note.hasTransform) }
        for (tag, count) in fontChangesByTag {
            browser?.measure.counter("style.font-size.changed.\(tag)", ["count": count])
        }
        if changes.kinds.contains(.paint) {
            state.display.paint.isNeeded = true
        }
    }

    private func startKeyframes(_ starts: [KeyframeStart]) {
        for start: KeyframeStart in starts where dom.animations(of: start.node)[start.key] == nil {
            _ = dom.addAnimation(continued(start.animation, start.key, of: start.node), key: start.key, of: start.node)
        }
    }

    private func checkVisited(_ links: [StyleLink]) {
        for link: StyleLink in links {
            let isVisited: Bool = tab?.hasVisited(baseURL.resolve(link.href).toString()) == true
            guard isVisited != dom.isVisitedLink(link.node) else { continue }
            dom.setVisitedLink(isVisited, of: link.node)
            dom[style: link.node].noteRepaint()
            state.display.paint.isNeeded = true
        }
    }
}
