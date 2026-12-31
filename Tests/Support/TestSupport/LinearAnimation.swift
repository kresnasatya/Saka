@testable import Engine

func linearAnimation(_ property: StyleProperty, from: AnimatedValue, to: AnimatedValue, frames: Int = 60) -> StyleAnimation {
    let pace: AnimationPace = AnimationPace(timing: FrameTiming(totalFrames: frames, easing: .linear))
    guard let animation: StyleAnimation = StyleAnimation(property: property, range: AnimationRange(from: from, to: to), pace: pace) else {
        preconditionFailure("The two values are of different kinds")
    }
    return animation
}
