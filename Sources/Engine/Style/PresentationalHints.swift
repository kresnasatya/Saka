import Foundation

// MARK: - PresentationalHints

enum PresentationalHints {
    // HTML §15.4.3: an img element's width and height attributes map to the CSS properties.
    static func declarations(tag: String?, attributes: [String: String]) -> [String: String] {
        guard tag == "img" else { return [:] }
        var declarations: [String: String] = [:]
        for name: String in ["width", "height"] {
            if let value: String = attributes[name], let dimension: Length = dimension(value) {
                declarations[name] = dimension.percent == 0 ? "\(dimension.px)px" : "\(dimension.percent)%"
            }
        }
        return declarations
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
