import Foundation

// MARK: - SVGFill

enum SVGFill {
    static let initial: BrowserColor = BrowserColor(red: 0, green: 0, blue: 0)

    // SVG 2 §13.4.1: fill is inherited, and starts out black.
    static func resolve(_ attributes: [String: String], inherited: BrowserColor?) -> BrowserColor? {
        for value: String? in [declaredFill(in: attributes["style"]), attributes["fill"]] {
            guard let value: String, let paint: Paint = parse(value) else { continue }
            switch paint {
            case .none: return nil
            case .inherit: return inherited
            case .color(let color): return color
            }
        }
        return inherited
    }

    private enum Paint {
        case none
        case inherit
        case color(BrowserColor)
    }

    // SVG 2 §13.2: a paint server that cannot be used is replaced by its fallback, or by
    // no paint at all. Saka has no paint servers, so every url() takes this path.
    private static func parse(_ text: String) -> Paint? {
        let value: String = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "none": return Paint.none
        case "inherit": return .inherit
        case "currentcolor": return .color(initial)
        default: break
        }
        guard value.hasPrefix("url(") else { return BrowserColor.parse(value).map({ Paint.color($0) }) }
        guard let close: String.Index = value.firstIndex(of: ")") else { return nil }
        return parse(String(value[value.index(after: close)...])) ?? Paint.none
    }

    private static func declaredFill(in style: String?) -> String? {
        guard let style: String else { return nil }
        for declaration: Substring in style.split(separator: ";").reversed() {
            let parts: [Substring] = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2,
                parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "fill"
            else { continue }
            return String(parts[1])
        }
        return nil
    }
}
