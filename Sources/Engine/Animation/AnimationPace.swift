// MARK: - AnimationPace

struct AnimationPace {
    enum Repetition {
        case once
        case loop
        case alternate
    }

    let timing: FrameTiming
    var repetition: Repetition = .once
}
