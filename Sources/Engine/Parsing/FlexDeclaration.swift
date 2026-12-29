import Foundation

// MARK: - FlexDeclaration

enum FlexDeclaration {
    private static let flowNames: [String] = ["flex-direction", "flex-wrap"]
    private static let contentNames: [String] = ["align-content", "justify-content"]
    private static let partNames: [String] = ["flex-grow", "flex-shrink", "flex-basis"]
    static let shorthands: Set<String> = ["flex", "flex-flow", "place-content"]
    static let names: Set<String> = shorthands.union(flowNames + contentNames + partNames + ["order"])

    static func isFlexName(_ name: String) -> Bool {
        guard let first: UInt8 = name.utf8.first else { return false }
        switch first {
        case UInt8(ascii: "a"): return name == "align-content"
        case UInt8(ascii: "f"): return name.hasPrefix("flex")
        case UInt8(ascii: "j"): return name == "justify-content"
        case UInt8(ascii: "o"): return name == "order"
        default: return false
        }
    }

    static func longhandNames(of shorthand: String) -> [String] {
        switch shorthand {
        case "flex": return partNames
        case "flex-flow": return flowNames
        case "place-content": return contentNames
        default: return []
        }
    }

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        let targets: [String] = shorthands.contains(name) ? longhandNames(of: name) : [name]
        if WideKeyword(value) != nil {
            return Dictionary(uniqueKeysWithValues: targets.map({ ($0, value) }))
        }
        guard let values: [String] = shorthands.contains(name) ? expanded(name, value) : [value],
            zip(targets, values).allSatisfy({ isValid($0.0, $0.1) })
        else { return nil }
        return Dictionary(uniqueKeysWithValues: zip(targets, values))
    }

    private static func isValid(_ name: String, _ value: String) -> Bool {
        switch name {
        case "flex-direction": return FlexStyle.Direction(rawValue: value) != nil
        case "flex-wrap": return FlexStyle.Wrap(rawValue: value) != nil
        case "flex-grow", "flex-shrink": return factor(value) != nil
        case "flex-basis": return basis(value, units: RelativeLengths(font: TextStyle.initial.font, document: .initial)) != nil
        case "order": return order(value) != nil
        default: return content(value, for: name) != nil
        }
    }

    // MARK: - Shorthands

    private static func expanded(_ name: String, _ value: String) -> [String]? {
        guard let parts: [String] = GridValueScanner.components(value), let first: String = parts.first else { return nil }
        switch name {
        case "flex": return flex(parts)
        case "flex-flow": return flow(parts)
        default: return parts.count <= 2 ? [first, parts.last ?? first] : nil
        }
    }

    // CSS Flexbox 1 §7.1: a 0 without a unit is a factor, unless two factors come before it.
    private static func flex(_ parts: [String]) -> [String]? {
        if parts == ["none"] { return ["0", "0", "auto"] }
        var factors: [String] = []
        var basis: String?
        var followsFactor: Bool = false
        for part: String in parts {
            let mayBeFactor: Bool = factors.isEmpty || factors.count == 1 && followsFactor
            if mayBeFactor, factor(part) != nil {
                factors.append(part)
                followsFactor = true
            } else {
                guard basis == nil else { return nil }
                basis = part
                followsFactor = false
            }
        }
        return [factors.first ?? "1", factors.count == 2 ? factors[1] : "1", basis ?? "0%"]
    }

    // CSS Flexbox 1 §5.3
    private static func flow(_ parts: [String]) -> [String]? {
        let directions: [String] = parts.filter({ FlexStyle.Direction(rawValue: $0) != nil })
        let wraps: [String] = parts.filter({ FlexStyle.Wrap(rawValue: $0) != nil })
        guard directions.count <= 1, wraps.count <= 1, directions.count + wraps.count == parts.count else { return nil }
        return [directions.first ?? "row", wraps.first ?? "nowrap"]
    }

    // MARK: - Values

    // CSS Values 4 §5.3 and CSS Flexbox 1 §7.2: a factor is a number that is not negative.
    static func factor(_ value: String) -> CGFloat? {
        guard value.utf8.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) || "+-.e".utf8.contains($0) }), value.last != ".",
            let number: Double = Double(value), number.isFinite, number >= 0
        else { return nil }
        return CGFloat(number)
    }

    static func basis(_ value: String, units: RelativeLengths) -> FlexStyle.Basis? {
        switch value {
        case "auto": return .auto
        case "content": return .content
        default:
            guard let length: Length = units.positiveLength(value) else { return nil }
            return length == .px(0) && value.hasSuffix("%") ? .zeroPercent : .length(length)
        }
    }

    static func order(_ value: String) -> Int? {
        return GridValueScanner.integer(value).map({ Int(Int32(clamping: $0)) })
    }

    // CSS Box Alignment 3 §5.1: "left" and "right" only mean something along the text.
    static func content(_ value: String, for name: String) -> ContentAlignment? {
        guard let alignment: ContentAlignment = ContentAlignment(rawValue: value) else { return nil }
        return alignment.isHorizontal && name == "align-content" ? nil : alignment
    }
}
