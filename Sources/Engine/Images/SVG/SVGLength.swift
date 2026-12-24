import Foundation

// MARK: - SVGLength

enum SVGLength {
    static func pixels(_ text: String?) -> CGFloat? {
        guard let text: String else { return nil }
        var scanner: SVGNumberScanner = SVGNumberScanner(text)
        scanner.skipWhitespace()
        guard let value: CGFloat = scanner.number(), value >= 0,
            let unit: CGFloat = pixelsPerUnit(scanner.remainder)
        else { return nil }
        return value * unit
    }

    // CSS Values 4 §6.2
    private static func pixelsPerUnit(_ name: String) -> CGFloat? {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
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
