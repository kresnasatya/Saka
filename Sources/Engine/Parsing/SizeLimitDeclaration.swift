// MARK: - SizeLimitDeclaration

// CSS Sizing 3 §3.1.2 and §3.1.3
enum SizeLimitDeclaration {
    static let names: Set<String> = ["min-width", "min-height", "max-width", "max-height"]

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)
        let isKeyword: Bool = value == (name.hasPrefix("min") ? "auto" : "none") || WideKeyword(value) != nil
        guard isKeyword || units.positiveLength(value) != nil, GridValueScanner.components(value)?.count == 1 else { return nil }
        return [name: value]
    }
}
