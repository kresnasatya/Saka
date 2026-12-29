import Foundation

// MARK: - PresentationalHints

enum PresentationalHints {
    private static let alignedTags: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6", "p"]

    // HTML §15.3.3, §15.3.4 and §15.3.8
    private static func alignment(_ value: String?) -> TextAlign? {
        switch value?.lowercased() {
        case "center", "middle": return .center
        case "left": return .left
        case "right": return .right
        case "justify": return .justify
        default: return nil
        }
    }

    static func blockAlignment(_ value: String?) -> String? {
        switch alignment(value) {
        case .center?: return TextAlign.blocksCenter.rawValue
        case .left?: return TextAlign.blocksLeft.rawValue
        case .right?: return TextAlign.blocksRight.rawValue
        case let align: return align?.rawValue
        }
    }

    // HTML §15.4.3: an img element's width and height attributes map to the CSS properties.
    static func declarations(tag: String?, attributes: [String: String]) -> [String: String] {
        if tag == "div" { return blockAlignment(attributes["align"]).map({ ["text-align": $0] }) ?? [:] }
        if let tag: String, alignedTags.contains(tag) { return alignment(attributes["align"]).map({ ["text-align": $0.rawValue] }) ?? [:] }
        if tag == "textarea" { return textAreaSize(attributes) }
        guard tag == "img" else { return [:] }
        var declarations: [String: String] = [:]
        for name: String in ["width", "height"] {
            if let value: String = attributes[name], let dimension: Length = dimension(value) {
                declarations[name] = dimension.percent == 0 ? "\(dimension.px)px" : "\(dimension.percent)%"
            }
        }
        return declarations
    }

    // HTML §15.5.17: as many characters and lines as the page asks for, and room for a scrollbar.
    private static func textAreaSize(_ attributes: [String: String]) -> [String: String] {
        let columns: Int = positive(attributes["cols"]) ?? 20
        let rows: Int = positive(attributes["rows"]) ?? 2
        return ["width": "calc(\(columns)ch + 8px)", "height": "\(rows)lh"]
    }

    // HTML §2.3.4.2
    private static func positive(_ text: String?) -> Int? {
        let digits: Substring? = text?.drop(while: { $0.isWhitespace }).prefix(while: { $0.isASCII && $0.isNumber })
        return digits.flatMap({ Int($0) }).flatMap({ $0 > 0 ? $0 : nil })
    }

    // HTML §2.3.4.4: digits with an optional fraction, then "%" for a percentage; anything
    // else after the number is ignored.
    static func dimension(_ text: String) -> Length? {
        let trimmed: Substring = text.drop(while: { $0.isWhitespace })
        let whole: Substring = trimmed.prefix(while: { $0.isASCII && $0.isNumber })
        guard !whole.isEmpty else { return nil }
        var number: String = String(whole)
        var rest: Substring = trimmed.dropFirst(whole.count)
        if rest.first == "." {
            let fraction: Substring = rest.dropFirst().prefix(while: { $0.isASCII && $0.isNumber })
            if !fraction.isEmpty { number += ".\(fraction)" }
            rest = rest.dropFirst(1 + fraction.count)
        }
        guard let value: Double = Double(number), value.isFinite else { return nil }
        return rest.first == "%" ? .percent(CGFloat(value)) : .px(CGFloat(value))
    }
}
