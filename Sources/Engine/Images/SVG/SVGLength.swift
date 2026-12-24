import Foundation

// MARK: - SVGLength

enum SVGLength {
    static func pixels(_ text: String?) -> CGFloat? {
        guard let (value, unit): (CGFloat, String) = parse(text), value >= 0 else { return nil }
        return pixelsPerUnit(unit).map({ value * $0 })
    }

    static func coordinate(_ text: String?, percentOf basis: CGFloat) -> CGFloat? {
        guard let (value, unit): (CGFloat, String) = parse(text) else { return nil }
        return unit == "%" ? value * basis / 100 : pixelsPerUnit(unit).map({ value * $0 })
    }

    static func fraction(_ text: String?) -> CGFloat? {
        guard let (value, unit): (CGFloat, String) = parse(text), unit.isEmpty || unit == "%" else { return nil }
        return min(max(unit.isEmpty ? value : value / 100, 0), 1)
    }

    private static func parse(_ text: String?) -> (value: CGFloat, unit: String)? {
        guard let text: String else { return nil }
        var scanner: SVGNumberScanner = SVGNumberScanner(text)
        scanner.skipWhitespace()
        guard let value: CGFloat = scanner.number() else { return nil }
        return (value, scanner.remainder.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    // CSS Values 4 §6.2
    private static func pixelsPerUnit(_ name: String) -> CGFloat? {
        switch name {
        case "", "px": return 1
        case "in": return 96
        case "cm": return 96 / 2.54
        case "mm": return 96 / 25.4
        case "q": return 96 / 101.6
        case "pt": return 96 / 72
        case "pc": return 16
        default: return nil
        }
    }
}
