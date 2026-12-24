import Foundation

// MARK: - MediaQueryParser

enum MediaQueryParser {
    private static let reservedTypes: Set<String> = ["not", "only", "and", "or", "layer"]

    // Media Queries 4 §2.1: an empty list matches everything. §3.2: a query outside the
    // grammar becomes "not all" and leaves the rest of its list alone.
    static func conditions(_ text: String) -> [MediaCondition] {
        guard !text.allSatisfy({ $0.isWhitespace }) else { return [] }
        return ConditionScanner(Array(text)).splitAtCommas().map({ query($0) ?? .constant(false) })
    }

    // MARK: - Queries

    private static func query(_ text: ConditionScanner) -> MediaCondition? {
        var scanner: ConditionScanner = text
        scanner.skipWhitespace()
        if let condition: MediaCondition = condition(scanner) { return condition }

        let isNegated: Bool = scanner.takeKeyword("not")
        if !isNegated { _ = scanner.takeKeyword("only") }
        let type: String = scanner.name().lowercased()
        guard !type.isEmpty, !reservedTypes.contains(type) else { return nil }
        scanner.skipWhitespace()
        var result: MediaCondition = .constant(type == "all" || type == "screen")
        if scanner.takeKeyword("and") {
            guard let features: MediaCondition = scanner.condition(allowsOr: false, operand: operand, combine: combine) else { return nil }
            result = .all([result, features])
        }
        guard scanner.isAtEnd else { return nil }
        return isNegated ? .not(result) : result
    }

    private static func condition(_ text: ConditionScanner) -> MediaCondition? {
        var scanner: ConditionScanner = text
        let condition: MediaCondition? = scanner.condition(operand: operand, combine: combine)
        return scanner.isAtEnd ? condition : nil
    }

    private static func operand(_ scanner: inout ConditionScanner) -> MediaCondition? {
        switch scanner.operand() {
        case nil: return nil
        case .unreadable?: return .unknown
        case .parentheses(let inner)?: return condition(inner) ?? feature(String(inner.chars)) ?? .unknown
        }
    }

    private static func combine(_ operation: ConditionOperator, _ conditions: [MediaCondition]) -> MediaCondition {
        switch operation {
        case .not: return .not(conditions[0])
        case .all: return .all(conditions)
        case .any: return .any(conditions)
        }
    }

    // MARK: - Features

    private static func feature(_ text: String) -> MediaCondition? {
        let lowered: String = text.lowercased()
        if let colon: String.Index = lowered.firstIndex(of: ":") {
            return plain(trimmed(lowered[..<colon]), trimmed(lowered[lowered.index(after: colon)...]))
        }
        if lowered.contains(where: { "<>=".contains($0) }) { return range(lowered) }
        return boolean(trimmed(lowered[...]))
    }

    // Media Queries 4 §2.4.4: "min-" and "max-" stand for ">=" and "<=".
    private static func plain(_ name: String, _ value: String) -> MediaCondition? {
        let prefixes: [(text: String, comparison: MediaCondition.Comparison)] = [("min-", .atLeast), ("max-", .atMost), ("", .equal)]
        for prefix in prefixes where name.hasPrefix(prefix.text) {
            if let axis: MediaCondition.Axis = axis(String(name.dropFirst(prefix.text.count))) {
                return length(value).map({ .size(axis, prefix.comparison, $0) })
            }
        }
        switch (name, value) {
        case ("orientation", "landscape"): return .landscape
        case ("orientation", "portrait"): return .not(.landscape)
        case ("prefers-color-scheme", "dark"): return .prefersDark
        case ("prefers-color-scheme", "light"): return .not(.prefersDark)
        case ("forced-colors", "active"): return .forcedColors
        case ("forced-colors", "none"): return .not(.forcedColors)
        default:
            guard let feature: Fixed = fixed[name], feature.values.contains(value) else { return nil }
            return .constant(feature.current == value)
        }
    }

    // Media Queries 4 §2.4.2: without a value, a feature is false when it is zero or "none".
    private static func boolean(_ name: String) -> MediaCondition? {
        if let axis: MediaCondition.Axis = axis(name) { return .size(axis, .greater, 0) }
        switch name {
        case "orientation", "prefers-color-scheme": return .constant(true)
        case "forced-colors": return .forcedColors
        default: return fixed[name].map({ .constant($0.current != "none" && $0.current != "no-preference") })
        }
    }

    // MARK: - Ranges

    // Media Queries 4 §2.4.3: "a < width", "width > a", or "a < width < b", where both signs
    // of the long form point the same way.
    private static func range(_ text: String) -> MediaCondition? {
        guard let (parts, signs): ([String], [MediaCondition.Comparison]) = split(text) else { return nil }
        if parts.count == 2 {
            if let axis: MediaCondition.Axis = axis(parts[0]) {
                return length(parts[1]).map({ .size(axis, signs[0], $0) })
            }
            guard let axis: MediaCondition.Axis = axis(parts[1]) else { return nil }
            return length(parts[0]).map({ .size(axis, signs[0].mirrored, $0) })
        }
        let isRising: Bool = signs.allSatisfy({ $0 == .less || $0 == .atMost })
        let isFalling: Bool = signs.allSatisfy({ $0 == .greater || $0 == .atLeast })
        guard parts.count == 3, isRising || isFalling, let axis: MediaCondition.Axis = axis(parts[1]),
            let first: CGFloat = length(parts[0]), let last: CGFloat = length(parts[2])
        else { return nil }
        return .all([.size(axis, signs[0].mirrored, first), .size(axis, signs[1], last)])
    }

    private static func split(_ text: String) -> (parts: [String], signs: [MediaCondition.Comparison])? {
        var parts: [String] = []
        var signs: [MediaCondition.Comparison] = []
        var rest: Substring = text[...]
        while let position: String.Index = rest.firstIndex(where: { "<>=".contains($0) }) {
            parts.append(trimmed(rest[..<position]))
            let sign: Character = rest[position]
            rest = rest[rest.index(after: position)...]
            let isInclusive: Bool = sign != "=" && rest.first == "="
            if isInclusive { rest = rest.dropFirst() }
            switch sign {
            case "<": signs.append(isInclusive ? .atMost : .less)
            case ">": signs.append(isInclusive ? .atLeast : .greater)
            default: signs.append(.equal)
            }
        }
        parts.append(trimmed(rest))
        return parts.contains("") ? nil : (parts, signs)
    }

    // MARK: - Values

    private struct Fixed {
        let current: String
        let values: Set<String>
    }

    private static let fixed: [String: Fixed] = [
        "hover": Fixed(current: "hover", values: ["none", "hover"]),
        "any-hover": Fixed(current: "hover", values: ["none", "hover"]),
        "pointer": Fixed(current: "fine", values: ["none", "coarse", "fine"]),
        "any-pointer": Fixed(current: "fine", values: ["none", "coarse", "fine"]),
        "prefers-reduced-motion": Fixed(current: "no-preference", values: ["no-preference", "reduce"]),
        "prefers-contrast": Fixed(current: "no-preference", values: ["no-preference", "more", "less", "custom"]),
        "inverted-colors": Fixed(current: "none", values: ["none", "inverted"]),
        "scripting": Fixed(current: "enabled", values: ["none", "initial-only", "enabled"]),
    ]

    private static func axis(_ name: String) -> MediaCondition.Axis? {
        switch name {
        case "width": return .width
        case "height": return .height
        default: return nil
        }
    }

    // Media Queries 4 §1.3: relative units use the initial font size, never the page's.
    private static func length(_ value: String) -> CGFloat? {
        if Double(value) == 0 { return 0 }
        let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)
        guard !RelativeLengths.isViewportRelative(value) else { return nil }
        return units.length(value)?.fixed
    }

    private static func trimmed(_ text: Substring) -> String {
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
