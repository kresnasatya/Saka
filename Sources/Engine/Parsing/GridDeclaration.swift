import Foundation

// MARK: - GridDeclaration

enum GridDeclaration {
    private static let placeNames: [String] = ["grid-row-start", "grid-column-start", "grid-row-end", "grid-column-end"]
    private static let gapNames: [String] = ["row-gap", "column-gap"]
    static let shorthands: Set<String> = ["gap", "grid-row", "grid-column", "grid-area"]
    static let names: Set<String> = shorthands.union(placeNames + gapNames + ["grid-template-columns"])
    private static let wideKeywords: Set<String> = ["initial", "unset", "revert", "revert-layer"]

    static func longhandNames(of shorthand: String) -> [String] {
        switch shorthand {
        case "gap": return gapNames
        case "grid-row", "grid-column": return ["\(shorthand)-start", "\(shorthand)-end"]
        case "grid-area": return placeNames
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
        guard name == "gap" else { return places(value, count: longhandNames(of: name).count) }
        guard let parts: [String] = GridValueScanner.components(value), let row: String = parts.first, parts.count <= 2 else { return nil }
        return [row, parts.last ?? row]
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
        default: return line(value) != nil
        }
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
