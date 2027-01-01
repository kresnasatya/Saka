import Foundation

// MARK: - StandInPicture

struct StandInPicture {
    let root: FrameID
    var frames: [FrameID: StandInFrame]
    let shown: FrameSnapshot
    let window: PaintWindow

    var animates: Bool { frames.values.contains(where: { $0.animates }) }

    mutating func hover(at point: Point?, time: TimeInterval, _ trace: RenderTrace) -> StandInStep {
        guard let scroll: CGFloat = frames[root]?.scroll else { return StandInStep() }
        return frames[root]?.hover(at: point.map({ Point(x: $0.x, y: $0.y + scroll) }), time: time, trace) ?? StandInStep()
    }

    mutating func animate(to time: TimeInterval, _ trace: RenderTrace) -> StandInStep {
        var all: StandInStep = StandInStep()
        for id: FrameID in Array(frames.keys) {
            guard let step: StandInStep = frames[id]?.animate(to: time, trace) else { continue }
            all.effects.merge(step.effects, uniquingKeysWith: { (_: EffectUpdate, new: EffectUpdate) -> EffectUpdate in new })
            all.repaints = all.repaints || step.repaints
        }
        return all
    }
}
