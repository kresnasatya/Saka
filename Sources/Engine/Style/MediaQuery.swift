import Foundation

// MARK: - MediaCondition

indirect enum MediaCondition: Hashable, Sendable {
    enum Axis: Hashable, Sendable {
        case width
        case height
    }

    enum Comparison: Hashable, Sendable {
        case less
        case atMost
        case equal
        case atLeast
        case greater
    }

    case constant(Bool)
    case unknown
    case size(Axis, Comparison, CGFloat)
    case landscape
    case prefersDark
    case forcedColors
    case not(MediaCondition)
    case all([MediaCondition])
    case any([MediaCondition])
}

// MARK: - MediaQuery

struct MediaQuery: Hashable, Sendable {
    private let allOfAny: [[MediaCondition]]

    static func parse(_ text: String) -> MediaQuery {
        let conditions: [MediaCondition] = MediaQueryParser.conditions(text)
        let fixed: [Bool?] = conditions.map({ $0.fixedResult })
        if conditions.isEmpty || fixed.contains(true) { return MediaQuery(allOfAny: []) }
        return MediaQuery(allOfAny: [zip(conditions, fixed).filter({ $0.1 != false }).map({ $0.0 })])
    }

    private init(allOfAny: [[MediaCondition]]) {
        self.allOfAny = allOfAny
    }

    var isAlways: Bool { allOfAny.isEmpty }
    var isNever: Bool { allOfAny.contains(where: { $0.isEmpty }) }

    // CSS Conditional 3 §2: rules inside nested groups apply when every group applies.
    func nested(in outer: MediaQuery?) -> MediaQuery {
        guard let outer: MediaQuery else { return self }
        return MediaQuery(allOfAny: outer.allOfAny + allOfAny)
    }

    // Media Queries 4 §3.1: a query that is still unknown at the top does not match.
    func matches(_ features: MediaFeatures) -> Bool {
        return allOfAny.allSatisfy({ $0.contains(where: { $0.evaluate(features) == true }) })
    }
}

// MARK: - Evaluation

extension MediaCondition {
    // Media Queries 4 §3.1: "not unknown" is unknown, "and" is false if anything in it is
    // false, and "or" is true if anything in it is true.
    func evaluate(_ features: MediaFeatures) -> Bool? {
        switch self {
        case .constant(let value): return value
        case .unknown: return nil
        case .size(let axis, let comparison, let limit):
            return comparison.holds(axis == .width ? features.viewport.width : features.viewport.height, limit)
        case .landscape: return features.viewport.width > features.viewport.height
        case .prefersDark: return features.preferences.prefersDark
        case .forcedColors: return features.preferences.usesForcedColors
        case .not(let condition): return condition.evaluate(features).map({ !$0 })
        case .all(let conditions): return Self.combined(conditions.map({ $0.evaluate(features) }), decidedBy: false)
        case .any(let conditions): return Self.combined(conditions.map({ $0.evaluate(features) }), decidedBy: true)
        }
    }

    fileprivate var fixedResult: Bool? {
        guard isFixed else { return nil }
        return evaluate(MediaFeatures(preferences: ColorPreferences(prefersDark: false, usesForcedColors: false), viewport: .zero)) ?? false
    }

    private var isFixed: Bool {
        switch self {
        case .constant, .unknown: return true
        case .size, .landscape, .prefersDark, .forcedColors: return false
        case .not(let condition): return condition.isFixed
        case .all(let conditions):
            return conditions.allSatisfy({ $0.isFixed }) || conditions.contains(.constant(false))
        case .any(let conditions):
            return conditions.allSatisfy({ $0.isFixed }) || conditions.contains(.constant(true))
        }
    }

    private static func combined(_ results: [Bool?], decidedBy decisive: Bool) -> Bool? {
        if results.contains(decisive) { return decisive }
        return results.contains(nil) ? nil : !decisive
    }
}

extension MediaCondition.Comparison {
    func holds(_ value: CGFloat, _ limit: CGFloat) -> Bool {
        switch self {
        case .less: return value < limit
        case .atMost: return value <= limit
        case .equal: return value == limit
        case .atLeast: return value >= limit
        case .greater: return value > limit
        }
    }

    var mirrored: MediaCondition.Comparison {
        switch self {
        case .less: return .greater
        case .atMost: return .atLeast
        case .equal: return .equal
        case .atLeast: return .atMost
        case .greater: return .less
        }
    }
}
