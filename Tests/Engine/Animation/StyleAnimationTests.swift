import Foundation
import Testing

@testable import Engine

@Suite
struct StyleAnimationTests {
    private static let kinds: [(property: StyleProperty, range: AnimationRange, middle: AnimatedValue)] = [
        (.opacity, AnimationRange(from: .number(1), to: .number(0)), .number(0.5)),
        (.width, AnimationRange(from: .length(10), to: .length(30)), .length(20)),
        (
            .backgroundColor,
            AnimationRange(from: .color(BrowserColor(red: 1, green: 0, blue: 0)), to: .color(BrowserColor(red: 0, green: 0, blue: 1))),
            .color(BrowserColor(red: 0.5, green: 0, blue: 0.5))
        ),
        (.transform, AnimationRange(from: .transform(.zero), to: .transform(Point(x: 8, y: -4))), .transform(Point(x: 4, y: -2))),
    ]

    // MARK: - Values

    @Test(arguments: kinds.indices)
    func eachKindGoesFromStartToEndAndStops(kind: Int) throws {
        let (property, range, middle): (StyleProperty, AnimationRange, AnimatedValue) = Self.kinds[kind]
        var animation: StyleAnimation = try #require(StyleAnimation(property: property, range: range, pace: Self.pace(2, .once)))
        #expect(Self.values(5, of: &animation) == [middle, range.to, nil, nil, nil])
    }

    @Test func easingShapesTheWay() throws {
        let timing: FrameTiming = FrameTiming(totalFrames: 4, easing: .easeIn)
        var animation: StyleAnimation = try #require(StyleAnimation(
            property: .opacity, range: AnimationRange(from: .number(0), to: .number(1)), pace: AnimationPace(timing: timing)
        ))
        #expect(Self.values(4, of: &animation) == [0.25, 0.5, 0.75, 1].map({ .number(Easing.easeIn.apply($0)) }))
    }

    @Test func valuesOfDifferentKindsCannotBeAnimated() {
        let range: AnimationRange = AnimationRange(from: .number(1), to: .length(2))
        #expect(StyleAnimation(property: .opacity, range: range, pace: Self.pace(2, .once)) == nil)
    }

    // MARK: - Repetition

    @Test func aLoopStartsAgainWithoutAGap() throws {
        var animation: StyleAnimation = try Self.fade(Self.pace(2, .loop))
        #expect(Self.values(6, of: &animation) == [0.5, 0, 0.5, 0, 0.5, 0].map({ .number($0) }))
    }

    @Test func anAlternatingLoopGoesBackAndForth() throws {
        var animation: StyleAnimation = try Self.fade(Self.pace(2, .alternate))
        #expect(Self.values(6, of: &animation) == [0.5, 0, 0.5, 1, 0.5, 0].map({ .number($0) }))
    }

    @Test(arguments: [AnimationPace.Repetition.once, .loop, .alternate], [0, -3])
    func anAnimationWithoutFramesEndsAtOnce(repetition: AnimationPace.Repetition, frames: Int) throws {
        var animation: StyleAnimation = try Self.fade(Self.pace(frames, repetition))
        #expect(Self.values(3, of: &animation) == [nil, nil, nil])
    }

    // MARK: - Copies

    @Test func steppingACopyLeavesTheOriginalAlone() throws {
        var animation: StyleAnimation = try Self.fade(Self.pace(2, .once))
        var copy: StyleAnimation = animation
        #expect(Self.values(3, of: &copy) == [.number(0.5), .number(0), nil])
        #expect(Self.values(1, of: &animation) == [.number(0.5)])
    }

    // MARK: - Keyframes

    @Test func keyframesAnimateOnlyWhatChangesFromStartToEnd() throws {
        let frames: [Keyframe] = [
            Keyframe(offset: 0, body: ["opacity": "1", "width": "10px", "height": "5px", "color": "red"]),
            Keyframe(offset: 1, body: ["opacity": "0", "width": "10px", "height": "auto", "color": "blue"]),
        ]
        let made: [StyleAnimation] = StyleAnimation.make(frames: frames, pace: Self.pace(2, .loop))
        #expect(made.map(\.property) == [.opacity])
        #expect(made.first?.range.from == .number(1))
        #expect(StyleAnimation.make(frames: [frames[0]], pace: Self.pace(2, .loop)).isEmpty)
    }

    // MARK: - Helpers

    private static func pace(_ frames: Int, _ repetition: AnimationPace.Repetition) -> AnimationPace {
        return AnimationPace(timing: FrameTiming(totalFrames: frames, easing: .linear), repetition: repetition)
    }

    private static func fade(_ pace: AnimationPace) throws -> StyleAnimation {
        return try #require(StyleAnimation(property: .opacity, range: AnimationRange(from: .number(1), to: .number(0)), pace: pace))
    }

    private static func values(_ count: Int, of animation: inout StyleAnimation) -> [AnimatedValue?] {
        var values: [AnimatedValue?] = []
        for _ in 0..<count { values.append(animation.nextValue()) }
        return values
    }
}
