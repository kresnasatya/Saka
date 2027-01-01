// MARK: - ContentVisibilityDeclaration

// CSS Containment 2 §4
enum ContentVisibilityDeclaration {
    static let name: String = "content-visibility"
    private static let keywords: Set<String> = ["visible", "hidden", "auto"]

    static func longhands(value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        guard keywords.contains(value) || WideKeyword(value) != nil else { return nil }
        return [name: value]
    }
}
