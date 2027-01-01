// MARK: - StyleAnimationStarts

struct StyleAnimationStarts {
    var transitions: [TransitionStart] = []
    var keyframes: [KeyframeRun] = []
}

// MARK: - TransitionStart

struct TransitionStart {
    let node: NodeID
    let animation: StyleAnimation
}

// MARK: - KeyframeRun

struct KeyframeRun {
    let node: NodeID
    let playback: KeyframePlayback
    let old: ComputedStyle
}
