import Foundation

// MARK: - GridDeclaration

enum GridDeclaration {
    private static let placeNames: [String] = ["grid-row-start", "grid-column-start", "grid-row-end", "grid-column-end"]
    private static let gapNames: [String] = ["row-gap", "column-gap"]
    private static let alignmentNames: [String] = ["align-items", "justify-items", "align-self", "justify-self"]
    static let shorthands: Set<String> = ["gap", "grid-row", "grid-column", "grid-area", "place-items", "place-self"]
    static let names: Set<String> = shorthands.union(placeNames + gapNames + alignmentNames + ["grid-template-columns"])
    private static let wideKeywords: Set<String> = ["initial", "unset", "revert", "revert-layer"]

    static func isGridName(_ name: String) -> Bool {
        guard let first: UInt8 = name.utf8.first else { return false }
        switch first {
        case UInt8(ascii: "a"), UInt8(ascii: "c"), UInt8(ascii: "g"), UInt8(ascii: "j"), UInt8(ascii: "p"), UInt8(ascii: "r"): return names.contains(name)
        default: return false
        }
    }

    static func longhandNames(of shorthand: String) -> [String] {
        switch shorthand {
        case "gap": return gapNames
        case "grid-row", "grid-column": return ["\(shorthand)-start", "\(shorthand)-end"]
        case "grid-area": return placeNames
        case "place-items": return ["align-items", "justify-items"]
        case "place-self": return ["align-self", "justify-self"]
        default: return []
        }
    }

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        let targets: [String] = shorthands.contains(name) ? longhandNames(of: name) : [name]
        if wideKeywords.contains(value) {
            return Dictionary(uniqueKeysWithValues: targets.map({ ($0, value) }))
        }
        guard let values: [String] = shorthands.contains(name) ? expanded(name, value) : [value],
            zip(targets, values).allSatisfy({ isValid($0.0, $0.1) })
        else { return nil }
        return Dictionary(uniqueKeysWithValues: zip(targets, values))
    }

    // MARK: - Shorthands

    private static func expanded(_ name: String, _ value: String) -> [String]? {
        guard name == "gap" || name.hasPrefix("place-") else { return places(value, count: longhandNames(of: name).count) }
        guard let parts: [String] = GridValueScanner.components(value), let first: String = parts.first, parts.count <= 2 else { return nil }
        return [first, parts.last ?? first]
    }

    // CSS Grid 1 §8.4: a missing line is automatic.
    private static func places(_ value: String, count: Int) -> [String]? {
        let lines: [String] = value.split(separator: "/", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
        guard lines.count <= count else { return nil }
        return lines + Array(repeating: "auto", count: count - lines.count)
    }

    private static func isValid(_ name: String, _ value: String) -> Bool {
        let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)
        switch name {
        case "grid-template-columns": return TrackListParser(units: units).parse(value) != nil
        case "row-gap", "column-gap": return value == "normal" || units.positiveLength(value) != nil
        case _ where alignmentNames.contains(name): return value == "auto" ? name.hasSuffix("-self") : alignment(value, for: name) != nil
        default: return line(value) != nil
        }
    }

    // MARK: - Alignment

    // CSS Box Alignment 3 §6.1: "left" and "right" only mean something along the text.
    static func alignment(_ value: String, for name: String) -> ItemAlignment? {
        guard let alignment: ItemAlignment = ItemAlignment(rawValue: value) else { return nil }
        return alignment.isHorizontal && name.hasPrefix("align-") ? nil : alignment
    }

    // MARK: - Lines

    // CSS Grid 1 §8.3: a line is not 0, a span is positive, and "span" may come second.
    static func line(_ raw: String) -> GridStyle.Line? {
        let value: String = GridValueScanner.normalized(raw)
        if value == "auto" { return .auto }
        guard var parts: [String] = GridValueScanner.components(value) else { return nil }
        let isSpan: Bool = parts.contains("span")
        if let index: Int = parts.firstIndex(of: "span") { parts.remove(at: index) }
        guard parts.count == 1, let number: Int = GridValueScanner.integer(parts[0]), number != 0 else { return nil }
        if isSpan { return number > 0 ? .span(min(number, GridStyle.trackLimit)) : nil }
        let lastLine: Int = GridStyle.trackLimit + 1
        return .number(max(-lastLine, min(number, lastLine)))
    }
}
