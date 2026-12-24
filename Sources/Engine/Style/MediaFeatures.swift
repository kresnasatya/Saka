import Foundation

struct MediaFeatures {
    static let anyScreen: String = "media-type:screen"
    private static let separator: Character = "&"
    private static let separatorByte: UInt8 = UInt8(ascii: "&")

    let preferences: ColorPreferences
    let viewport: Size

    func matches(_ query: String?) -> Bool {
        guard let m = query else { return true }
        switch m {
        case MediaFeatures.anyScreen: return true
        case "dark": return preferences.prefersDark
        case "light": return !preferences.prefersDark
        case "forced-colors:active": return preferences.usesForcedColors
        case "forced-colors:none": return !preferences.usesForcedColors
        default:
            guard m.utf8.contains(Self.separatorByte) else { return matchesWidth(m) }
            return m.split(separator: Self.separator).allSatisfy({ matches(String($0)) })
        }
    }

    // CSS Conditional 3 §2: rules inside nested groups apply when every group applies.
    static func nested(_ query: String, in outer: String?) -> String {
        guard let outer: String else { return query }
        return "\(outer)\(separator)\(query)"
    }

    private func matchesWidth(_ query: String) -> Bool {
        let parts: [Substring] = query.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let limit = Double(parts[1]) else { return false }
        let width: CGFloat = CGFloat(limit)
        switch parts[0] {
        case "max-width": return viewport.width <= width
        case "min-width": return viewport.width >= width
        case "width": return viewport.width == width
        default: return false
        }
    }
}
