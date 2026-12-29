import Foundation

// MARK: - TableDeclaration

// CSS 2.1 §17.5.2, §17.5.3 and §17.6
enum TableDeclaration {
    private static let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)

    static let names: Set<String> = ["border-collapse", "border-spacing", "table-layout", "vertical-align"]

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        guard WideKeyword(value) == nil else { return [name: value] }
        switch name {
        case "border-collapse": return ["collapse", "separate"].contains(value) ? [name: value] : nil
        case "table-layout": return ["auto", "fixed"].contains(value) ? [name: value] : nil
        case "border-spacing": return spacing(value, units: units) == nil ? nil : [name: value]
        default: return isVerticalAlign(value) ? [name: value] : nil
        }
    }

    // CSS Conditional 3 §6.1: Saka moves the contents of table cells, but not text or images in a line.
    static func supports(_ name: String, _ value: String) -> Bool {
        return name != "vertical-align" && longhands(of: name, value: value) != nil
    }

    // CSS 2.1 §17.6.1: one length counts for both directions.
    static func spacing(_ value: String, units: RelativeLengths) -> TableStyle.Spacing? {
        guard let parts: [String] = GridValueScanner.components(value), (1...2).contains(parts.count) else { return nil }
        let lengths: [CGFloat] = parts.compactMap({ units.px($0) }).filter({ $0 >= 0 })
        guard lengths.count == parts.count else { return nil }
        return TableStyle.Spacing(across: lengths[0], down: lengths[lengths.count - 1])
    }

    private static func isVerticalAlign(_ value: String) -> Bool {
        if TableStyle.VerticalAlign(rawValue: value) != nil || ["sub", "super", "text-top", "text-bottom"].contains(value) { return true }
        return value.hasSuffix("%") || units.px(value) != nil
    }
}
