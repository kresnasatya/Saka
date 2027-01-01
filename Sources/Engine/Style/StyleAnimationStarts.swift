// MARK: - StyleAnimationStarts

struct StyleAnimationStarts {
    var transitions: [TransitionStart] = []
    var keyframes: [KeyframeStart] = []
}

// MARK: - TransitionStart

struct TransitionStart {
    let node: NodeID
    let animation: StyleAnimation
}

// MARK: - KeyframeStart

struct KeyframeStart {
    let node: NodeID
    let key: AnimationKey
    let animation: StyleAnimation
}
