import Foundation

// MARK: - AnimationRange

struct AnimationRange {
    let from: AnimatedValue
    let to: AnimatedValue

    var reversed: AnimationRange { AnimationRange(from: to, to: from) }

    func value(at progress: Double) -> AnimatedValue? {
        switch (from, to) {
        case (.number(let old), .number(let new)):
            return .number(Self.mix(old, new, progress))
        case (.length(let old), .length(let new)):
            return .length(CGFloat(Self.mix(Double(old), Double(new), progress)))
        case (.color(let old), .color(let new)):
            return .color(BrowserColor(
                red: Self.mix(old.red, new.red, progress),
                green: Self.mix(old.green, new.green, progress),
                blue: Self.mix(old.blue, new.blue, progress),
                alpha: 1
            ))
        case (.transform(let old), .transform(let new)):
            return .transform(Point(
                x: CGFloat(Self.mix(Double(old.x), Double(new.x), progress)),
                y: CGFloat(Self.mix(Double(old.y), Double(new.y), progress))
            ))
        default:
            return nil
        }
    }

    private static func mix(_ old: Double, _ new: Double, _ progress: Double) -> Double {
        return old + (new - old) * progress
    }
}
